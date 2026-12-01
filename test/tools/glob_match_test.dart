import 'package:kehai/src/tools/glob_match.dart';
import 'package:test/test.dart';

void _check(
  String glob, {
  List<String> yes = const [],
  List<String> no = const [],
}) {
  final m = GlobMatcher(glob);
  for (final path in yes) {
    expect(m.matches(path), isTrue, reason: '$glob should match $path');
  }
  for (final path in no) {
    expect(m.matches(path), isFalse, reason: '$glob should not match $path');
  }
}

void main() {
  group('GlobMatcher', () {
    test('a glob without a slash matches the basename at any depth', () {
      _check(
        '*.dart',
        yes: ['a.dart', 'lib/a.dart', 'a/b/c.dart'],
        no: ['a.dart.txt', 'dart', 'a.dart/b.txt'],
      );
      _check('test', yes: ['test', 'x/test'], no: ['tests', 'test/a']);
    });

    test('a glob with a slash is anchored to the search root', () {
      _check(
        'lib/*.dart',
        yes: ['lib/a.dart'],
        no: ['x/lib/a.dart', 'lib/s/a.dart'],
      );
      _check('/a.txt', yes: ['a.txt'], no: ['x/a.txt']);
    });

    test('* does not cross a slash and ? matches one character', () {
      _check('a/*', yes: ['a/b'], no: ['a/b/c', 'a']);
      _check(
        'file?.txt',
        yes: ['file1.txt', 'x/fileZ.txt'],
        no: ['file.txt', 'file12.txt'],
      );
    });

    test('** spans any number of segments', () {
      _check(
        '**/*_test.dart',
        yes: ['a_test.dart', 't/a_test.dart', 't/s/a_test.dart'],
        no: ['a.dart', 't/a_test.dart.bak'],
      );
      _check('src/**', yes: ['src/a', 'src/a/b'], no: ['src', 'x/src/a']);
      _check('a/**/b', yes: ['a/b', 'a/x/b', 'a/x/y/b'], no: ['a/xb', 'b']);
      _check('**', yes: ['a', 'a/b/c']);
    });

    test('braces alternate', () {
      _check('*.{ts,tsx}', yes: ['a.ts', 'x/a.tsx'], no: ['a.js', 'a.t']);
      _check(
        '{lib,test}/*.dart',
        yes: ['lib/a.dart', 'test/b.dart'],
        no: ['bin/a.dart'],
      );
      _check('a{b,c{d,e}}f', yes: ['abf', 'acdf', 'acef'], no: ['acf']);
    });

    test('character classes with ranges and negation', () {
      _check('[ab].txt', yes: ['a.txt', 'b.txt'], no: ['c.txt', 'ab.txt']);
      _check('[!ab].txt', yes: ['c.txt'], no: ['a.txt']);
      _check('[^ab].txt', yes: ['c.txt'], no: ['b.txt']);
      _check('[a-c]x', yes: ['bx'], no: ['dx']);
    });

    test('matching is case-sensitive and specials are literal', () {
      _check('*.DART', yes: ['a.DART'], no: ['a.dart']);
      _check('a+b(1).txt', yes: ['a+b(1).txt'], no: ['aab(1).txt']);
      _check(r'\*.txt', yes: ['*.txt'], no: ['a.txt']);
    });

    test(
      'edge cases: inverted range, non-segment **, slash in class, '
      'brace in class, escaped slash, trailing backslash',
      () {
        _check('[z-a]', no: ['a', 'm', 'z']);
        _check('a{**,b}c', yes: ['axc', 'abc', 'ac'], no: ['a/x/c']);
        _check('x[/]y', no: ['x/y', 'x[/]y', 'xay']);
        _check('[{]x{a,b}', yes: ['{xa', '{xb'], no: ['{xc']);
        _check(r'a\/b', yes: ['a/b'], no: ['x/a/b']);
        _check(r'foo\', yes: [r'foo\'], no: ['foo']);
        _check('{a,b', yes: ['{a,b'], no: ['a', 'b']);
        _check(r'\{a,b\}', yes: ['{a,b}'], no: ['a', 'b']);
        _check('[]a]', yes: [']', 'a'], no: ['b']);
        _check('[!]a]', yes: ['b'], no: [']', 'a', '/']);
      },
    );

    test(
      'matching work grows linearly with path length and stays within '
      'worst-case step ceiling',
      () {
        // Repeated single-segment wildcards.
        final starGlob = GlobMatcher('*a*a*a*a*a*b');
        final s100 = starGlob.matchWithStats('a' * 100);
        final s1000 = starGlob.matchWithStats('a' * 1000);
        expect(s100.matched, isFalse);
        expect(s1000.matched, isFalse);
        expect(s1000.steps, lessThanOrEqualTo(s100.steps * 12));

        // Repeated multi-segment ** wildcards.
        final doubleStarGlob = GlobMatcher('**/a/**/a/**/a/**/b');
        final d50 = doubleStarGlob.matchWithStats(List.filled(50, 'a').join('/'));
        final d200 = doubleStarGlob.matchWithStats(
          List.filled(200, 'a').join('/'),
        );
        expect(d50.matched, isFalse);
        expect(d200.matched, isFalse);
        expect(d200.steps, lessThanOrEqualTo(d50.steps * 5));

        // Overlapping brace alternation at the 256-pattern cap: {a,aa}^8.
        final braceGlob = GlobMatcher('{a,aa}' * 8);
        expect(braceGlob.expandedPatternCount, 256);
        final longA = 'a' * 200;
        final bStats = braceGlob.matchWithStats(longA);
        expect(bStats.matched, isFalse);
        expect(
          bStats.steps,
          lessThanOrEqualTo(4 * braceGlob.expandedCharCount * longA.length),
        );

        // Wildcard + 8-way brace expansion at the 256-pattern cap.
        final worstGlob = GlobMatcher('*' + ('{a,b}' * 8));
        expect(worstGlob.expandedPatternCount, 256);
        expect(worstGlob.expandedCharCount, lessThanOrEqualTo(4096));
        final path101 = '${'a' * 100}z';
        final wStats = worstGlob.matchWithStats(path101);
        expect(wStats.matched, isFalse);
        expect(
          wStats.steps,
          lessThanOrEqualTo(4 * worstGlob.expandedCharCount * path101.length),
        );
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    test(
      'rejects globs exceeding pattern count, expanded length, or brace depth cap',
      () {
        expect(
          () => GlobMatcher('{a,aa}' * 9),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'glob exceeds expansion limit (max 256 patterns)',
            ),
          ),
        );
        expect(
          () => GlobMatcher('{a,aa}' * 30),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'glob exceeds expansion limit (max 256 patterns)',
            ),
          ),
        );
        expect(
          () => GlobMatcher('a' * 4097),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'glob exceeds expanded length limit (max 4096 chars)',
            ),
          ),
        );
        expect(
          () => GlobMatcher('${'a' * 200}${'{1,2}' * 5}'),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'glob exceeds expanded length limit (max 4096 chars)',
            ),
          ),
        );
        expect(
          () => GlobMatcher('${'{' * 17}a,b${'}' * 17}'),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'glob exceeds brace nesting limit (max 16 levels)',
            ),
          ),
        );
        expect(
          () => GlobMatcher('{a,b}{c,d}', maxExpandedPatterns: 2),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'glob exceeds expansion limit (max 2 patterns)',
            ),
          ),
        );
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  });
}
