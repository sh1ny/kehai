# Spec Delta

## ADDED Requirements

### Requirement: Bounded linear-time glob matching
Glob filtering in `grep` and `find` SHALL match paths in time `O(sum(|pattern_i|) * |path|)` without regular-expression backtracking, preserving `rg`-style glob semantics (`*`, `**`, `?`, `[...]`, `{a,b}`, `\` escapes, case sensitivity, and slash-based root anchoring). Upfront brace expansion SHALL enforce default caps of 256 patterns, 4096 total expanded chars (also capping brace-free globs), and 16 brace nesting levels; globs exceeding any cap MUST settle `error` before `rg` starts.

#### Scenario: Existing glob semantics preserved
- **WHEN** `GlobMatcher` evaluates every pattern and path in `test/tools/glob_match_test.dart`
- **THEN** each path produces the same boolean match result as the pre-change `GlobMatcher`

#### Scenario: Edge-case glob syntax handled deterministically
- **WHEN** `GlobMatcher` evaluates an inverted character range (`[z-a]`), `**` adjacent to non-`/` text after brace expansion (`a{**,b}c`), or `/` inside a character class (`x[/]y`)
- **THEN** `[z-a]` matches no character without throwing, `a{**,b}c` treats the expanded `a**c` as single-segment `*` (matching `axc` and not `a/x/c`), and `x[/]y` does not match `x/y` (path separators are never matched by `[...]`)

#### Scenario: Matching work bounded linearly in path length and capped at worst-case expansion
- **WHEN** `GlobMatcher` matches repeated `*`/`**` wildcards or a glob at the expansion caps against paths of increasing length `N`
- **THEN** `matchWithStats(path).steps` grows linearly with `N`, and for a glob at the expansion caps it never exceeds `4 * expandedChars * path.length` (where `expandedChars <= 4096`) without exponential backtracking

#### Scenario: Oversized glob rejected at construction
- **WHEN** `GlobMatcher` is constructed with a glob exceeding the pattern cap (`{a,aa}` repeated 9 times -> 512 > 256), the total expanded length cap (including a brace-free glob longer than 4096 chars), or the brace nesting cap (17 nested `{...}` levels)
- **THEN** construction throws `FormatException` eagerly before allocating past the cap, with a message stating the violated limit (`glob exceeds expansion limit (max 256 patterns)`, `glob exceeds expanded length limit (max 4096 chars)`, or `glob exceeds brace nesting limit (max 16 levels)`)

#### Scenario: Search tools surface oversized glob as a tool error
- **WHEN** `grep` or `find` is invoked with a glob exceeding a cap (such as `{a,aa}` repeated 9 times)
- **THEN** the tool settles `error` with `complete: true`, summary `glob exceeds expansion limit (max 256 patterns)`, and `rg` is not started
