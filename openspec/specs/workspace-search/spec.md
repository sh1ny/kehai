# workspace-search Specification

## Purpose
Lets the model search file contents, find files by name and list directories in the workspace. Plain-text results are stored whole and are cut only by the central composer.

## Requirements

### Requirement: Ripgrep resolution
`grep` and `find` SHALL run `rg`. It comes from the `rgPath` set in the user configuration, else from `PATH`. A missing or unrunnable `rg` is a visible error naming both ways to fix it, never a fallback to a slower in-process search.

#### Scenario: rg found on PATH
- **WHEN** no `rgPath` is configured and `rg` is on `PATH`
- **THEN** `grep` runs that `rg` and the call's summary names the `rg` version it used

#### Scenario: rg missing
- **WHEN** `rgPath` is unset and no `rg` is on `PATH`, or `rgPath` names a file that does not exist
- **THEN** the call settles `error` with `rg not found; install ripgrep or set rgPath in <config path>` and no search runs

### Requirement: Content search
`grep` SHALL take a pattern and optional path, glob, case-insensitivity and literal flags. It returns one line per match as `<path>:<line>: <text>`, with paths relative to the workspace root and in rg's order. Ignore files are respected as rg does by default. No matches settles `ok` with an empty body and the summary `no matches`.

#### Scenario: Matches rendered per line
- **WHEN** `grep` searches `class SessionWriter` under `lib`
- **THEN** the result contains `lib/src/session/writer.dart:130: final class SessionWriter {` and the summary states the match and file counts

#### Scenario: No matches or invalid pattern
- **WHEN** `grep` searches a pattern found nowhere, or the invalid regex `(`
- **THEN** the first settles `ok` with summary `no matches` and an empty body; the second settles `error` with rg's own error text

### Requirement: File finding
`find` SHALL take a glob and an optional path. It returns one workspace-relative path per line, as `rg --files` lists them with that glob, respecting ignore files unless `hidden` or `no_ignore` is set. The output is never cut by the tool.

#### Scenario: Find Dart tests
- **WHEN** `find` runs with glob `**/*_test.dart` under `test`
- **THEN** every listed path ends in `_test.dart`, `test/session/journal_test.dart` is among them, and the summary states the count

#### Scenario: Missing search path
- **WHEN** `find` runs under a path that does not exist
- **THEN** the call settles `error` with `no such directory <path>` and rg is not started

### Requirement: Directory listing
`ls` SHALL list one directory, not recursively, one entry per line, sorted by name. Directories end in `/` and symbolic links in `@`. Hidden entries are included. The summary states the entry count.

#### Scenario: List a directory
- **WHEN** `ls` runs on `lib`
- **THEN** the body is exactly `kehai.dart` and `src/`, in that order

#### Scenario: Not a directory
- **WHEN** `ls` runs on a file or a missing path
- **THEN** the call settles `error` with `<path> is not a directory` or `no such directory <path>`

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
