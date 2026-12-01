# Proposal

## Why

`GlobMatcher` (`lib/src/tools/glob_match.dart`) compiles globs to a Dart `RegExp` and matches synchronously on the engine isolate. Overlapping brace alternations such as `{a,aa}` repeated N times can backtrack exponentially against a long filename (issue sh1ny/kehai#5), hanging the engine isolate because Dart regexes have no timeout and `find`/`grep` are auto-approved.

This is an off-milestone bugfix (issue #5); it does not belong to milestone M2 and does not modify `openspec/roadmap.md`.

Manual branch gate note: this checkout is an Orca-created worktree already on `bugfix/linear-glob-matching` (from `origin/main`). `sw vcs state` confirmed a clean working tree and `openspec/changes/archive/` contains no prior `linear-glob-matching` entry.

## What Changes

- Replace the `RegExp` compiler in `lib/src/tools/glob_match.dart` with a pure-Dart, linear-time segment-wise glob matcher that expands balanced `{...}` braces up front under explicit resource caps (expanded pattern count, total expanded characters, and brace nesting depth).
- Reject globs that exceed the brace-expansion caps with a `FormatException` before allocating past the cap.
- Validate and construct `GlobMatcher` in `GrepTool.run` and `FindTool.run` (`lib/src/tools/search.dart`) before probing or launching `rg`, settling cap violations as a visible `ResultStatus.error` tool outcome.
- Add unit tests proving existing glob semantics are unchanged, matching work grows linearly with path length (via deterministic step counters, not elapsed-time assertions), and expansion caps are enforced in both `GlobMatcher` and `grep`/`find`.

## Capabilities

### New Capabilities

### Modified Capabilities
- `workspace-search`: Add requirement for bounded linear-time glob matching and visible error rejection when brace expansion exceeds the cap.

## Impact

- `lib/src/tools/glob_match.dart`: Replaced `RegExp` implementation with capped upfront brace expansion and segment-wise two-pointer matching.
- `lib/src/tools/search.dart`: `GrepTool.run` and `FindTool.run` construct `GlobMatcher` early and convert `FormatException` into a tool `error` outcome; `SearchLineRewriter._accept` memoizes the last filtered path; `_runRg` checks `context.cancel` between chunks.
- `test/tools/glob_match_test.dart` and `test/tools/search_tools_test.dart`: Keep all existing glob tests unchanged and add work-count linearity, cap enforcement, and tool error tests.
- No public API (`lib/kehai.dart`) or dependency changes.

## Decision Making

DECISION_MAKING: autonomous
- **Source:** setting

### S1: Fix mechanism and scope for issue #5

- **Choice:** Replace `RegExp` in `GlobMatcher` with a pure-Dart linear-time segment-wise matcher with capped upfront brace expansion, scoped strictly to issue #5 (`glob_match.dart`, `search.dart`, and their tests).
- **Rejected:** Running regex matching in a worker isolate under a wall-clock deadline (adds isolate overhead, still wastes CPU until timeout, and conflicts with deterministic non-timing tests); touching M2 roadmap items (out of scope).
- **Reversal cost:** low
- **Important:** no
- **Chosen by:** user
