# Tasks

## Test map

| Requirement | Scenario | Test file | Test name | State |
|---|---|---|---|---|
| workspace-search → Bounded linear-time glob matching | Existing glob semantics preserved | `test/tools/glob_match_test.dart` | `GlobMatcher` (all 7 existing tests) | green |
| workspace-search → Bounded linear-time glob matching | Edge-case glob syntax handled deterministically | `test/tools/glob_match_test.dart` | `edge cases: inverted range, non-segment **, slash in class, brace in class, escaped slash, trailing backslash` | green |
| workspace-search → Bounded linear-time glob matching | Matching work bounded linearly in path length and capped at worst-case expansion | `test/tools/glob_match_test.dart` | `matching work grows linearly with path length and stays within worst-case step ceiling` | green |
| workspace-search → Bounded linear-time glob matching | Oversized glob rejected at construction | `test/tools/glob_match_test.dart` | `rejects globs exceeding pattern count, expanded length, or brace depth cap` | green |
| workspace-search → Bounded linear-time glob matching | Search tools surface oversized glob as a tool error | `test/tools/search_tools_test.dart` | `grep and find reject oversized glob before starting rg` | green |

## 1. Linear-time glob matcher

- [x] 1.1 Write failing unit tests in `test/tools/glob_match_test.dart` for edge cases (`[z-a]`, `a{**,b}c`, `x[/]y`, `[{]x{a,b}`, `a\/b`, trailing `\`), deterministic work-count linearity (`matchWithStats(path).steps` linear in `N` and `<= 4 * expandedChars * path.length` at the caps, with a generous outer timeout only as hang guard), and cap rejections (`maxExpandedPatterns = 256`, `maxExpandedChars = 4096` incl. brace-free, `maxBraceDepth = 16`); verify they fail before implementation.
- [x] 1.2 Replace `RegExp` in `lib/src/tools/glob_match.dart` with the capped upfront brace expander and segment-wise two-pointer matcher, exposing `expandedPatternCount` and `matchWithStats`, and recording carried constraints C1 and C3 in `GlobMatcher`'s doc comment.
- [x] 1.3 Re-run all tests in `test/tools/glob_match_test.dart` (including all 7 unchanged existing tests) and flip the `glob_match_test.dart` rows in the Test map to `green`.

## 2. Search tool error boundary, path memo, and cancellation

- [x] 2.1 Write failing tests in `test/tools/search_tools_test.dart` verifying: (a) `grep` and `find` reject `{a,aa}` repeated 9 times with `ResultStatus.error`, `complete: true`, exact summary `glob exceeds expansion limit (max 256 patterns)`, without probing or starting `rg`; (b) `SearchLineRewriter` memoizes consecutive identical file paths; (c) `_runRg` stops on cancellation between output chunks in job and direct modes.
- [x] 2.2 Update `lib/src/tools/search.dart`: construct `GlobMatcher` in `GrepTool.run` and `FindTool.run` before `_rgOf` catching `FormatException` with `failure(e.message)`, add 1-entry last-path memo to `SearchLineRewriter._accept`, and add per-chunk `context.cancel.isCancelled` checks to both `_runRg` rewrite loops.
- [x] 2.3 Run `test/tools/search_tools_test.dart`, verify all tests pass, and flip the `search_tools_test.dart` row in the Test map to `green`.

## 3. Format, analyze, and validate

- [ ] 3.1 Run `dart format --output=none --set-exit-if-changed`, `dart analyze`, and `openspec validate linear-glob-matching --strict`; verify zero issues and run full tests (or note gaming-check skip if active).
