/// A linear-time glob matcher in rg's glob syntax.
///
/// `*` stays inside a path segment, `**` spans segments (`**/` at the start of
/// a pattern or after a `/` also matches zero segments; trailing `**` after `/`
/// requires at least one segment), `?` is one character that is not `/`,
/// `[...]` is a character class (`!` or `^` negates, `a-z` ranges, never
/// matches `/`), `{a,b}` alternates and `\` escapes. Matching is
/// case-sensitive, as rg's is.
library;

/// A glob over `/`-separated paths relative to a search root.
///
/// A glob without a `/` (outside `[...]`) matches the basename at any depth;
/// one with a `/` is anchored to the root.
///
/// Invariant (C1): `GlobMatcher` must never compile globs to Dart `RegExp`,
/// because Dart regex alternation can backtrack exponentially with no timeout
/// on the engine isolate.
///
/// Invariant (C3): `GrepTool` and `FindTool` must construct `GlobMatcher`
/// before probing or launching `rg` and catch [FormatException] to return
/// `failure(e.message)` (`ResultStatus.error`, `complete: true`).
final class GlobMatcher {
  /// Default cap on expanded brace alternatives.
  static const int defaultMaxExpandedPatterns = 256;

  /// Default cap on total UTF-16 code units across all expanded alternatives
  /// (also caps raw input glob length).
  static const int defaultMaxExpandedChars = 4096;

  /// Default cap on nested `{...}` brace depth.
  static const int defaultMaxBraceDepth = 16;

  /// Compiles [glob] using upfront capped brace expansion and segment-wise
  /// two-pointer matching.
  ///
  /// Throws [FormatException] eagerly when [glob] exceeds
  /// [maxExpandedPatterns], [maxExpandedChars], or [maxBraceDepth].
  factory GlobMatcher(
    String glob, {
    int maxExpandedPatterns = defaultMaxExpandedPatterns,
    int maxExpandedChars = defaultMaxExpandedChars,
    int maxBraceDepth = defaultMaxBraceDepth,
  }) {
    if (maxExpandedPatterns < 1) {
      throw RangeError.value(maxExpandedPatterns, 'maxExpandedPatterns', '>= 1');
    }
    if (maxExpandedChars < 1) {
      throw RangeError.value(maxExpandedChars, 'maxExpandedChars', '>= 1');
    }
    if (maxBraceDepth < 1) {
      throw RangeError.value(maxBraceDepth, 'maxBraceDepth', '>= 1');
    }
    if (glob.length > maxExpandedChars) {
      throw FormatException(
        'glob exceeds expanded length limit (max $maxExpandedChars chars)',
      );
    }

    final anchored = _hasSlashOutsideClass(glob);
    final pattern = glob.startsWith('/') ? glob.substring(1) : glob;

    final balance = _checkBraces(pattern, maxBraceDepth);
    final List<String> expanded;
    if (balance.balanced && balance.hasBraces) {
      expanded = _expandBraces(
        pattern,
        maxExpandedPatterns: maxExpandedPatterns,
        maxExpandedChars: maxExpandedChars,
      );
    } else {
      expanded = [pattern];
    }

    var totalChars = 0;
    final compiled = <_CompiledPattern>[];
    for (final alt in expanded) {
      totalChars += alt.length;
      compiled.add(_compileExpanded(alt, anchored: anchored));
    }
    return GlobMatcher._(
      glob: glob,
      patterns: compiled,
      expandedCharCount: totalChars,
    );
  }

  GlobMatcher._({
    required this.glob,
    required List<_CompiledPattern> patterns,
    required this.expandedCharCount,
  }) : _patterns = patterns;

  /// The glob as given.
  final String glob;

  final List<_CompiledPattern> _patterns;

  /// Number of expanded brace alternatives compiled for this glob.
  int get expandedPatternCount => _patterns.length;

  /// Total UTF-16 code units across all expanded alternatives.
  final int expandedCharCount;

  /// Whether the relative path [path] (with `/` separators) matches.
  bool matches(String path) => _matchInternal(path, null);

  /// Test-only helper that returns both the match result and the comparison
  /// step count, for deterministic linearity tests without wall-clock timing.
  ({bool matched, int steps}) matchWithStats(String path) {
    final counter = _StepCounter();
    final matched = _matchInternal(path, counter);
    return (matched: matched, steps: counter.steps);
  }

  bool _matchInternal(String path, _StepCounter? counter) {
    List<(int, int)>? pathSegments;
    int? basenameStart;

    for (final pattern in _patterns) {
      if (pattern.matchAll) {
        counter?.steps++;
        return true;
      }
      if (!pattern.anchored) {
        basenameStart ??= _basenameStart(path);
        if (_matchSegment(
          pattern.segments.first.pattern!,
          path,
          basenameStart,
          path.length,
          counter,
        )) {
          return true;
        }
      } else {
        pathSegments ??= _splitPathSegments(path);
        if (_matchSegments(pattern.segments, path, pathSegments, counter)) {
          return true;
        }
      }
    }
    return false;
  }
}

final class _StepCounter {
  int steps = 0;
}

int _basenameStart(String path) {
  final lastSlash = path.lastIndexOf('/');
  return lastSlash < 0 ? 0 : lastSlash + 1;
}

List<(int, int)> _splitPathSegments(String path) {
  final segments = <(int, int)>[];
  var start = 0;
  for (var i = 0; i < path.length; i++) {
    if (path.codeUnitAt(i) == 0x2f) {
      segments.add((start, i));
      start = i + 1;
    }
  }
  segments.add((start, path.length));
  return segments;
}

bool _hasSlashOutsideClass(String glob) {
  for (var i = 0; i < glob.length; i++) {
    final c = glob.codeUnitAt(i);
    if (c == 0x5c) {
      // Escaped slash (`\/`) still acts as a segment separator and anchors.
      if (i + 1 < glob.length && glob.codeUnitAt(i + 1) == 0x2f) {
        return true;
      }
      i++;
    } else if (c == 0x5b) {
      final close = _classEnd(glob, i);
      if (close >= 0) i = close;
    } else if (c == 0x2f) {
      return true;
    }
  }
  return false;
}

/// Checks whether braces pair up (skipping escapes and `[...]` classes) and
/// enforces [maxBraceDepth] when balanced.
({bool balanced, bool hasBraces}) _checkBraces(
  String pattern,
  int maxBraceDepth,
) {
  var depth = 0;
  var maxDepth = 0;
  for (var i = 0; i < pattern.length; i++) {
    final c = pattern.codeUnitAt(i);
    if (c == 0x5c) {
      i++;
    } else if (c == 0x5b) {
      final close = _classEnd(pattern, i);
      if (close >= 0) i = close;
    } else if (c == 0x7b) {
      depth++;
      if (depth > maxDepth) maxDepth = depth;
    } else if (c == 0x7d) {
      if (--depth < 0) return (balanced: false, hasBraces: false);
    }
  }
  if (depth != 0) return (balanced: false, hasBraces: false);
  if (maxDepth > maxBraceDepth) {
    throw FormatException(
      'glob exceeds brace nesting limit (max $maxBraceDepth levels)',
    );
  }
  return (balanced: true, hasBraces: maxDepth > 0);
}

List<String> _expandBraces(
  String pattern, {
  required int maxExpandedPatterns,
  required int maxExpandedChars,
}) {
  final (results, _) = _expandSequence(
    pattern,
    0,
    stopAtCommaOrClose: false,
    maxExpandedPatterns: maxExpandedPatterns,
    maxExpandedChars: maxExpandedChars,
  );
  return results;
}

(List<String>, int) _expandSequence(
  String pattern,
  int start, {
  required bool stopAtCommaOrClose,
  required int maxExpandedPatterns,
  required int maxExpandedChars,
}) {
  var current = <String>[''];
  var currentChars = 0;
  var i = start;
  var literalStart = start;

  void appendLiteral(int end) {
    if (end <= literalStart) return;
    final slice = pattern.substring(literalStart, end);
    final newChars = currentChars + slice.length * current.length;
    if (newChars > maxExpandedChars) {
      throw FormatException(
        'glob exceeds expanded length limit (max $maxExpandedChars chars)',
      );
    }
    current = [for (final prefix in current) '$prefix$slice'];
    currentChars = newChars;
  }

  while (i < pattern.length) {
    final c = pattern.codeUnitAt(i);
    if (c == 0x5c) {
      i += (i + 1 < pattern.length) ? 2 : 1;
      continue;
    }
    if (c == 0x5b) {
      final close = _classEnd(pattern, i);
      i = close >= 0 ? close + 1 : i + 1;
      continue;
    }
    if (stopAtCommaOrClose && (c == 0x2c || c == 0x7d)) {
      appendLiteral(i);
      return (current, i);
    }
    if (c == 0x7b) {
      appendLiteral(i);
      final (alternatives, nextIndex) = _expandGroup(
        pattern,
        i + 1,
        maxExpandedPatterns: maxExpandedPatterns,
        maxExpandedChars: maxExpandedChars,
      );
      final nextCount = current.length * alternatives.length;
      if (nextCount > maxExpandedPatterns) {
        throw FormatException(
          'glob exceeds expansion limit (max $maxExpandedPatterns patterns)',
        );
      }
      var altChars = 0;
      for (final a in alternatives) {
        altChars += a.length;
      }
      final nextChars =
          currentChars * alternatives.length + altChars * current.length;
      if (nextChars > maxExpandedChars) {
        throw FormatException(
          'glob exceeds expanded length limit (max $maxExpandedChars chars)',
        );
      }
      final combined = <String>[];
      for (final prefix in current) {
        for (final alt in alternatives) {
          combined.add('$prefix$alt');
        }
      }
      current = combined;
      currentChars = nextChars;
      i = nextIndex;
      literalStart = i;
      continue;
    }
    i++;
  }

  appendLiteral(i);
  return (current, i);
}

(List<String>, int) _expandGroup(
  String pattern,
  int start, {
  required int maxExpandedPatterns,
  required int maxExpandedChars,
}) {
  final all = <String>[];
  var totalChars = 0;
  var i = start;
  while (true) {
    final (branch, end) = _expandSequence(
      pattern,
      i,
      stopAtCommaOrClose: true,
      maxExpandedPatterns: maxExpandedPatterns,
      maxExpandedChars: maxExpandedChars,
    );
    if (all.length + branch.length > maxExpandedPatterns) {
      throw FormatException(
        'glob exceeds expansion limit (max $maxExpandedPatterns patterns)',
      );
    }
    for (final s in branch) {
      totalChars += s.length;
      if (totalChars > maxExpandedChars) {
        throw FormatException(
          'glob exceeds expanded length limit (max $maxExpandedChars chars)',
        );
      }
      all.add(s);
    }
    if (end >= pattern.length) return (all, end);
    final delim = pattern.codeUnitAt(end);
    i = end + 1;
    if (delim == 0x7d) return (all, i);
  }
}

final class _CompiledPattern {
  const _CompiledPattern({
    required this.anchored,
    required this.matchAll,
    required this.segments,
  });

  final bool anchored;
  final bool matchAll;
  final List<_CompiledSegment> segments;
}

final class _CompiledSegment {
  const _CompiledSegment.doubleStar() : isDoubleStar = true, pattern = null;
  const _CompiledSegment.pattern(this.pattern) : isDoubleStar = false;

  final bool isDoubleStar;
  final _SegmentPattern? pattern;
}

final class _SegmentPattern {
  const _SegmentPattern(this.atoms);

  final List<_Atom> atoms;
}

sealed class _Atom {
  const _Atom();
  bool matchesCodeUnit(int codeUnit);
}

final class _StarAtom extends _Atom {
  const _StarAtom();
  @override
  bool matchesCodeUnit(int codeUnit) => true;
}

final class _AnyCharAtom extends _Atom {
  const _AnyCharAtom();
  @override
  bool matchesCodeUnit(int codeUnit) => codeUnit != 0x2f;
}

final class _LiteralAtom extends _Atom {
  const _LiteralAtom(this.codeUnit);
  final int codeUnit;
  @override
  bool matchesCodeUnit(int codeUnit) => codeUnit == this.codeUnit;
}

final class _CharClassAtom extends _Atom {
  const _CharClassAtom({required this.negated, required this.ranges});

  final bool negated;
  final List<(int, int)> ranges;

  @override
  bool matchesCodeUnit(int codeUnit) {
    if (codeUnit == 0x2f) return false;
    var hit = false;
    for (final (lo, hi) in ranges) {
      if (codeUnit >= lo && codeUnit <= hi) {
        hit = true;
        break;
      }
    }
    return negated ? !hit : hit;
  }
}

_CompiledPattern _compileExpanded(String pattern, {required bool anchored}) {
  final segments = <_CompiledSegment>[];
  var atoms = <_Atom>[];
  var starCount = 0;
  var hasNonStar = false;

  void finishSegment() {
    if (!hasNonStar && starCount >= 2) {
      // Collapse consecutive `**` segments.
      if (segments.isEmpty || !segments.last.isDoubleStar) {
        segments.add(const _CompiledSegment.doubleStar());
      }
    } else {
      segments.add(_CompiledSegment.pattern(_SegmentPattern(atoms)));
    }
    atoms = <_Atom>[];
    starCount = 0;
    hasNonStar = false;
  }

  for (var i = 0; i < pattern.length; i++) {
    final c = pattern.codeUnitAt(i);
    if (c == 0x2f) {
      finishSegment();
      continue;
    }
    if (c == 0x5c) {
      if (i + 1 < pattern.length) {
        final next = pattern.codeUnitAt(++i);
        if (next == 0x2f) {
          finishSegment();
          continue;
        }
        hasNonStar = true;
        atoms.add(_LiteralAtom(next));
      } else {
        hasNonStar = true;
        atoms.add(const _LiteralAtom(0x5c));
      }
      continue;
    }
    if (c == 0x2a) {
      starCount++;
      if (atoms.isEmpty || atoms.last is! _StarAtom) {
        atoms.add(const _StarAtom());
      }
      continue;
    }
    if (c == 0x3f) {
      hasNonStar = true;
      atoms.add(const _AnyCharAtom());
      continue;
    }
    if (c == 0x5b) {
      final close = _classEnd(pattern, i);
      hasNonStar = true;
      if (close < 0) {
        atoms.add(const _LiteralAtom(0x5b));
      } else {
        atoms.add(_parseCharClass(pattern.substring(i + 1, close)));
        i = close;
      }
      continue;
    }
    hasNonStar = true;
    atoms.add(_LiteralAtom(c));
  }
  finishSegment();

  final matchAll = segments.length == 1 && segments.first.isDoubleStar;
  return _CompiledPattern(
    anchored: anchored,
    matchAll: matchAll,
    segments: segments,
  );
}

bool _matchSegments(
  List<_CompiledSegment> patSegs,
  String path,
  List<(int, int)> pathSegs,
  _StepCounter? counter,
) {
  var pi = 0;
  var si = 0;
  var starPi = -1;
  var starSi = -1;
  final pLen = patSegs.length;
  final sLen = pathSegs.length;

  while (si < sLen || pi < pLen) {
    counter?.steps++;
    if (pi < pLen) {
      final seg = patSegs[pi];
      if (seg.isDoubleStar) {
        if (pi == pLen - 1) {
          // Trailing `**` requires at least one remaining segment (e.g.
          // `src/**` matches `src/a` and `src/`, not `src`).
          if (si < sLen) return true;
        } else {
          starPi = pi;
          starSi = si;
          pi++;
          continue;
        }
      } else if (si < sLen) {
        final (sStart, sEnd) = pathSegs[si];
        if (_matchSegment(seg.pattern!, path, sStart, sEnd, counter)) {
          pi++;
          si++;
          continue;
        }
      }
    }
    if (starPi != -1 && starSi < sLen) {
      starSi++;
      si = starSi;
      pi = starPi + 1;
      continue;
    }
    return false;
  }
  return true;
}

bool _matchSegment(
  _SegmentPattern pat,
  String path,
  int start,
  int end,
  _StepCounter? counter,
) {
  final atoms = pat.atoms;
  final pLen = atoms.length;
  var px = 0;
  var nx = start;
  var starPx = -1;
  var starNx = -1;

  while (nx < end || px < pLen) {
    counter?.steps++;
    if (px < pLen) {
      final atom = atoms[px];
      if (atom is _StarAtom) {
        starPx = px;
        starNx = nx;
        px++;
        continue;
      }
      if (nx < end && atom.matchesCodeUnit(path.codeUnitAt(nx))) {
        px++;
        nx++;
        continue;
      }
    }
    if (starPx != -1 && starNx < end) {
      starNx++;
      nx = starNx;
      px = starPx + 1;
      continue;
    }
    return false;
  }
  return true;
}

/// The index of the `]` that closes the class opened at [open], or -1.
int _classEnd(String pattern, int open) {
  var i = open + 1;
  if (i < pattern.length && (pattern[i] == '!' || pattern[i] == '^')) i++;
  // A `]` right after the opening is a member.
  if (i < pattern.length && pattern[i] == ']') i++;
  while (i < pattern.length) {
    if (pattern[i] == ']') return i;
    i++;
  }
  return -1;
}

_CharClassAtom _parseCharClass(String body) {
  var negate = false;
  var i = 0;
  if (body.isNotEmpty && (body[0] == '!' || body[0] == '^')) {
    negate = true;
    i = 1;
  }
  final ranges = <(int, int)>[];
  while (i < body.length) {
    final lo = body.codeUnitAt(i);
    if (i + 2 < body.length && body.codeUnitAt(i + 1) == 0x2d) {
      final hi = body.codeUnitAt(i + 2);
      if (lo <= hi) {
        ranges.add((lo, hi));
      }
      i += 3;
    } else {
      ranges.add((lo, lo));
      i++;
    }
  }
  return _CharClassAtom(negated: negate, ranges: ranges);
}
