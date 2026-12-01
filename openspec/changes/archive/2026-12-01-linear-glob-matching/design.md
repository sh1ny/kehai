# Design

## Triage

| Trigger | Applies? | Evidence |
|---|---|---|
| T1 Components (new component, or 3+ with directed relationships) | No | Modifies `lib/src/tools/glob_match.dart` and its existing callers (`SearchLineRewriter`, `GrepTool`, `FindTool`) in `lib/src/tools/search.dart`. |
| T2 State (persistent state, caches, 3+ state machine) | No | `GlobMatcher` compiles immutable pattern data at construction; `SearchLineRewriter` adds only a 1-entry last-path memo beside its existing `_lastPath` field. |
| T3 Concurrency (background work, workers/isolates, async, retries) | No | Matching stays synchronous on the calling isolate; no worker isolate or timer is introduced. |
| T4 Boundaries (data format, migration, shared interface, IPC, external) | No | `GlobMatcher` is internal (`lib/src/tools/glob_match.dart`, not exported by `lib/kehai.dart`), and `grep`/`find` keep their existing `ToolOutcome` contract. |
| T5 Volume (grows without a fixed bound) | Yes | Uncapped `{a,b}` expansion grows as `2^N`, raw globs can be arbitrarily long, and checkout file paths/line counts can be arbitrarily large; compilation and matching both require hard bounds. |
| T6 Risk (security, money, data loss, unrecoverable user data) | Yes | Model-written globs in auto-approved `find`/`grep` can hang the engine isolate via exponential backtracking (DoS, issue #5). |

TIER: FULL

## Context

See [proposal.md](proposal.md) for motivation and scope.

Current implementation and callers:
- `GlobMatcher` (`lib/src/tools/glob_match.dart:13-24`) stores `final String glob` and exposes `GlobMatcher(this.glob)` and `bool matches(String path)`.
- `_compile` (`lib/src/tools/glob_match.dart:26-87`) translates the glob into a `RegExp(..., dotAll: true)`. Root anchoring is determined by `glob.contains('/')` before stripping a single leading `/` (`lib/src/tools/glob_match.dart:28-29`).
- `**` is recognized when two or more consecutive `*` appear at a boundary (`lib/src/tools/glob_match.dart:43-59`): `**/` matches zero or more segments, trailing `**` after `/` (or bare `**`) matches across `/`, and any other `**` acts as single-segment `*`.
- Character classes `[...]` use `_classEnd` and `_class` (`lib/src/tools/glob_match.dart:65-72`, `106-130`): optional leading `!` or `^` negates and excludes `/`; a `]` right after `[`, `[!`, or `[^` is a literal member; an unclosed `[` is literal; `\` inside `[...]` is literal.
- Balanced `{...}` braces are checked by `_balanced` (`lib/src/tools/glob_match.dart:90-103`) and compiled to `(?:...|...)` (`lib/src/tools/glob_match.dart:73-80`), which causes exponential backtracking in Dart's `RegExp` engine on overlapping alternatives. Unbalanced braces are treated as literal characters.
- `SearchLineRewriter` (`lib/src/tools/search.dart:332`, `338`, `445-462`) holds `final GlobMatcher? filter` and `_lastPath`, calling `accept.matches(utf8.decode(path, allowMalformed: true))` on every `rg` output line (every file for `find`, every match line for `grep`).
- `GrepTool.run` (`lib/src/tools/search.dart:852-865`) and `FindTool.run` (`lib/src/tools/search.dart:916-928`) resolve the target, probe `rg` via `_rgOf`, and construct `GlobMatcher` without catching exceptions. Tool errors use `failure(String summary)` (`lib/src/tools/file_access.dart:48`); uncaught exceptions are caught by `_invoke` (`lib/src/tools/runtime.dart:1038-1048`) as `ResultStatus.error` with `summary: 'tool error: $e'` and `complete: false`.
- Existing glob semantics tests live in `test/tools/glob_match_test.dart:19-80`.

Threat model: a local agent engine matching model-written globs against filenames in the user's checkout. In scope: engine hangs / denial of service and wrong match results. Out of scope: an attacker who already controls the user's machine.

## Decisions

### D1: Segment-wise two-pointer matcher with capped upfront brace expansion

- **Choice:** Replace `_compile` with a two-stage compiler: (1) check raw glob length and expand balanced `{...}` groups up front into flat brace-free glob strings (skipping `\` escapes and `[...]` character classes while checking balance and splitting alternatives), and (2) tokenize each expanded string into segments before splitting on `/` (so `[...]` is parsed as an atom rather than split on an internal `/`), compiling each segment into either `_DoubleStar` or a `_SegmentPattern` of literal, `?`, `*`, and `_CharClass` atoms while collapsing consecutive `*` and consecutive `**` segments. Match each expanded pattern with two-pointer backtracking at both the segment level (`**` vs path segments) and the character level (`*` vs code units within a segment), returning `true` on the first matching alternative.
- **Rejected:** (a) Running `RegExp` in a worker isolate with a deadline, because it adds isolate/IPC complexity, still burns CPU until the deadline, and relies on wall-clock timing; (b) Building a full Thompson NFA engine, because capped upfront brace expansion plus segment-wise two-pointer matching is simpler to audit, preserves `rg` segment semantics directly, and satisfies issue #5 without NFA state-set overhead.
- **Reversal cost:** low
- **Important:** no
- **Chosen by:** user

### D2: Tight expansion caps applying to all globs, and exact failure messages

- **Choice:** Enforce three caps during compilation and brace expansion, configurable via optional named constructor parameters on `GlobMatcher` with tight defaults so worst-case per-path work stays small on the engine isolate (consistent with ADR 0004):
  - `maxExpandedPatterns = 256` (maximum number of expanded brace alternatives; covers practical combinations like 4×4×4×4 = 256 while stopping `{a,aa}` repeated 9 times = 512)
  - `maxExpandedChars = 4096` (maximum sum of UTF-16 code-unit lengths across all expanded alternatives; also checked in O(1) on the raw input `glob.length` for every glob before expansion, using the same `glob exceeds expanded length limit (max $maxExpandedChars chars)` message)
  - `maxBraceDepth = 16` (maximum nesting depth of `{...}` groups)
  Check every cap eagerly before allocating the next Cartesian product step or descending deeper, and throw `FormatException` with exact messages:
  - `glob exceeds expansion limit (max $maxExpandedPatterns patterns)`
  - `glob exceeds expanded length limit (max $maxExpandedChars chars)`
  - `glob exceeds brace nesting limit (max $maxBraceDepth levels)`
- **Rejected:** (a) Uncapped expansion or large 65536-char / 1024-pattern caps, because `Σ|pattern_i| × |path|` at 65536 chars over 50k paths can stall the engine isolate for minutes; (b) Pattern-count cap alone without a raw/expanded character cap or depth cap, because brace-free globs would be unbounded and deeply nested `{{...}}` could overflow the call stack; (c) Silently falling back to literal braces when a cap is exceeded, because it would return wrong search results instead of surfacing the error.
- **Reversal cost:** low
- **Important:** yes (changes what users and models see: globs exceeding a cap now fail with `FormatException` / tool `error`)
- **Chosen by:** agent

### D3: Early glob validation in `GrepTool` and `FindTool`, last-path memo in `SearchLineRewriter`, and per-chunk cancellation in `_runRg`

- **Choice:**
  1. Construct `GlobMatcher` in `GrepTool.run` and `FindTool.run` right after `_resolveTarget` and before `_rgOf` / `_runRg`. Catch `FormatException` and return `failure(e.message)` so the tool settles `ResultStatus.error` with a clean summary, `complete: true`, and no `rg` probe or launch.
  2. In `SearchLineRewriter._accept` (`lib/src/tools/search.dart:445-462`), memoize the last tested raw path bytes and boolean match result (`_lastFilteredPath`, `_lastFilteredMatched`) so consecutive `grep` match lines from the same file reuse the prior glob decision without re-decoding UTF-8 or re-running `GlobMatcher.matches`.
  3. In both rewrite loops of `_runRg` (`lib/src/tools/search.dart:670-680` job mode, `lib/src/tools/search.dart:763-771` direct mode), check `context.cancel.isCancelled` after each `rewriter.add(chunk)` and return `_cancelled` (direct mode: after `run.kill()`), so glob filtering over a large `rg` output stops within one chunk of a cancel.
- **Rejected:** (a) Letting `FormatException` escape to `_invoke` (`lib/src/tools/runtime.dart:1038-1048`), because that wraps the message in `tool error: FormatException: ...`, marks `complete: false`, and wastes an `rg` probe; (b) Re-matching identical consecutive file paths on every `grep` hit line, because multi-match files would multiply glob work unnecessarily; (c) Checking only `context.output.isClosed` in the rewrite loops, because job mode would not stop on cancellation while filtering a large stored output file.
- **Reversal cost:** low
- **Important:** no
- **Chosen by:** agent

### D4: Deterministic work-count instrumentation for linearity testing

- **Choice:** Expose `int get expandedPatternCount` and a test-only `({bool matched, int steps}) matchWithStats(String path)` helper on `GlobMatcher` (no `package:meta` / `@visibleForTesting` import, since `package:meta` is not a direct dependency in `pubspec.yaml:8-18` and `lib/src/tools/glob_match.dart` is internal). `matchWithStats` runs the exact same matching loop while counting segment and character comparison steps. Tests follow three deterministic CI rules: (1) assert work counts and outcomes, never elapsed wall-clock time; (2) use a real-time limit only as a generous outer hang guard; (3) test both linear growth with path length `N` and the absolute step ceiling `4 * expandedChars * path.length` (where `expandedChars <= 4096`) at the expansion caps against a long path.
- **Rejected:** Elapsed-time `Stopwatch` assertions, because hosted Windows CI runners vary 10-50x in speed; adding `package:meta` as a dependency solely for an annotation on an internal file.
- **Reversal cost:** low
- **Important:** no
- **Chosen by:** agent

### Decision summary

| # | Decision | Choice | Rejected | Reversal cost | Important | Chosen by |
|---|---|---|---|---|---|---|
| S1 | Fix mechanism and scope | Linear segment-wise matcher with capped brace expansion, scoped to issue #5 | Worker isolate with deadline; M2 scope creep | low | no | user |
| D1 | Matching algorithm | Capped upfront brace expansion + segment-wise two-pointer matcher | Worker isolate; Thompson NFA | low | no | user |
| D2 | Expansion caps | `maxExpandedPatterns=256`, `maxExpandedChars=4096` (incl. raw glob length), `maxBraceDepth=16`; exact `FormatException` messages | Uncapped; loose 65536/1024 caps; count-only cap; silent literal fallback | low | yes | agent |
| D3 | Tool error boundary, memo & cancel | Validate `GlobMatcher` before `_rgOf` returning `failure(e.message)`; memoize last tested path in `SearchLineRewriter`; check `context.cancel` per chunk in `_runRg` | Escaping exception (`complete: false`, wasted probe); re-matching every `grep` line of same file; uncancellable job-mode rewrite loop | low | no | agent |
| D4 | Linearity test seam | `expandedPatternCount` + internal `matchWithStats` step counter (no `package:meta`) | Elapsed-time `Stopwatch` assertions; adding `meta` dep | low | no | agent |

## Assumptions

None

## Carried constraints

- **C1:** `GlobMatcher` must not compile globs to Dart `RegExp`, because Dart regex alternation can backtrack exponentially with no timeout on the engine isolate. Kind: invariant. Destination: `doc comment: lib/src/tools/glob_match.dart GlobMatcher`
- **C2:** Brace expansion enforces fixed default caps (256 patterns, 4096 total expanded chars including brace-free globs, 16 brace nesting levels) eagerly and rejects globs over any cap with `FormatException` before `rg` starts. Kind: invariant. Destination: `spec: specs/workspace-search/spec.md → Requirement: Bounded linear-time glob matching`
- **C3:** `GrepTool` and `FindTool` must construct `GlobMatcher` before `_rgOf` and catch `FormatException` to return `failure(e.message)` (`ResultStatus.error`, `complete: true`). Kind: invariant. Destination: `doc comment: lib/src/tools/glob_match.dart GlobMatcher`

## Diagrams (FULL)

No T1-T4 trigger applies. Data flow within the existing search path:

```mermaid
flowchart LR
  Input["Tool input glob"] --> Expand["Brace expander (caps: 256 patterns, 4096 chars, depth 16)"]
  Expand -->|exceeds cap| Err["FormatException -> failure(e.message), rg not started"]
  Expand -->|ok| Compile["Segment compiler (parse [...] before '/', collapse *, **)"]
  Compile --> Matcher["GlobMatcher (immutable)"]
  Matcher --> Rewriter["SearchLineRewriter (1-entry path memo) -> two-pointer match"]
```

## State & Ownership (FULL)

| State | Owner (sole writer) | Lifetime | Invalidation / rebuild | Authoritative copy |
|---|---|---|---|---|
| Compiled pattern list (`_patterns`, `_anchored`) | `GlobMatcher` constructor | Single `GlobMatcher` instance (one `grep`/`find` call) | Immutable; rebuilt per call | `GlobMatcher` instance |
| Last-path filter memo (`_lastFilteredPath`, `_lastFilteredMatched`) | `SearchLineRewriter._accept` | Single `SearchLineRewriter` instance (one `rg` stream) | Overwritten when next line's path bytes differ | `SearchLineRewriter` instance |

## Failure & Visibility (FULL)

| Component | Fails / dies mid-operation → | Recovery | Retry safe? | Who finds out |
|---|---|---|---|---|
| `GlobMatcher` constructor | Exceeds pattern, char, or brace depth cap → throws `FormatException` immediately | None needed; no partial state escapes | Yes (pure function) | Caller (`GrepTool`/`FindTool` catches and returns `ResultStatus.error`, `complete: true` to model and user) |
| `GlobMatcher.matches` | Cannot hang or throw on any valid UTF-16 `String` path | N/A | Yes (pure, stateless) | Caller receives `bool` |

## Resource Bounds (FULL)

| Queue / buffer / cache / transfer | Bound | At the bound | Timeout | At 10x / 100x |
|---|---|---|---|---|
| Expanded brace alternatives | `256` patterns | Eagerly throws `FormatException` before allocating next product | N/A (synchronous) | Stopped immediately at 257th alternative whether theoretical expansion is `2^9` or `2^100` |
| Total expanded pattern characters (incl. brace-free globs) | `4096` UTF-16 code units | Eagerly throws `FormatException` before copying next product (or immediately for brace-free glob > 4096) | N/A (synchronous) | Stopped immediately at 4097th code unit regardless of raw glob size (10x/100x raw glob rejected in O(1) length check) |
| Brace nesting depth | `16` levels | Eagerly throws `FormatException` before recursing | N/A (synchronous) | Stopped at depth 17, preventing call-stack overflow |
| Per-segment matching work | `O(\|patSeg\| × \|pathSeg\|)` via two-pointer algorithm | Each restart from last `*` scans at most `\|patSeg\|` atoms, at most `\|pathSeg\|` restarts | N/A | 10x/100x longer filename = 10x/100x steps (linear in `\|pathSeg\|`) |
| Per-path matching work (all alternatives) | `O(Σ\|pattern_i\| × \|path\|)`, bounded by `4096 × \|path\|` | Sums over at most 256 alternatives with total length ≤ 4096 | N/A | 10x/100x longer path = 10x/100x steps; 10x/100x larger glob rejected at 4096-char cap; worst case on 100-char path is ≤ ~4×10^5 integer ops |
| Paths per `grep`/`find` call | `rg` output stream; `grep` consecutive same-file lines memoized (1 entry) | `_runRg` checks `context.cancel` after each rewritten chunk (D3.3); per-call glob work is bounded by `<= 4096 * |path|` steps * number of `rg` output paths (about 2x10^10 steps worst case for 50k adversarially named files, far less for real filenames) and is cancellable between chunks | `_rgDeadline` covers `rg`; per-chunk cancellation covers rewrite loops | 10x/100x more `grep` matches in same file = 0 extra glob evaluations; 10x/100x distinct files scales linearly with file count |

## Flow & State Gaps (FULL)

- Matching is synchronous and stateless; `SearchLineRewriter`'s 1-entry path memo is single-threaded within one stream and cleared/discarded with the rewriter.
- `SearchLineRewriter` calls `filter!.matches(path)` only when path bytes change from the previous line; `_runRg` checks `context.cancel` after each rewritten chunk (D3.3); per-call glob work is bounded by `<= 4096 * |path|` steps * number of `rg` output paths (about 2x10^10 steps worst case for 50k adversarially named files, far less for real filenames) and is cancellable between chunks.
- Edge cases handled explicitly:
  - Unbalanced braces (e.g. `{a,b`, `a}b`) are treated as literal characters, matching existing `_balanced` behavior.
  - Braces and commas inside `[...]` character classes (e.g. `[{,}]`, `[{]x{a,b}`) are treated as class members, not brace alternations.
  - Escaped braces/commas (`\{`, `\}`, `\,`) are preserved as literals through expansion so they are not split or interpreted as syntax.
  - Escaped slash (`\/`) acts as a segment separator and anchors the glob, matching existing behavior (`a\/b` matches `a/b`). A trailing lone `\` is a literal `\`.
  - `/` inside `[...]` (e.g. `x[/]y`): character classes are tokenized before splitting on `/`, so `x[/]y` is a single segment containing a character class, and character classes never match `/` (a path separator), so `x[/]y` does not match `x/y` and does not silently degrade `[` into a literal.
  - Trailing `**` after `/` (e.g. `src/**`) requires the preceding `/` (matching `src/a` and `src/a/b`, not `src`), while `**/` matches zero or more segments (`a/**/b` matches `a/b`, `a/x/b`, `a/x/y/b`).
  - `**` adjacent to non-`/` text after brace expansion (e.g. `a{**,b}c` -> `a**c`) is treated as single-segment `*` (matches `axc`, not `a/x/c`).
  - Inverted character ranges in `[...]` (e.g. `[z-a]`) match no character rather than throwing.
  - Unanchored globs (`!glob.contains('/')`, checked outside `[...]`) match against the basename only (the substring after the last `/`, or the full path if no `/` is present), except bare `**` which matches any path.

## Mechanism Ledger (FULL)

| Mechanism | Built? | Why (harm nobody catches / expensive later) | Evidence that would change the call |
|---|---|---|---|
| Expanded pattern count cap (`256`) | Yes | Without it, `{a,aa}` repeated N times hangs or OOMs the engine isolate | Never remove; cap value can be tuned if real globs hit it |
| Total expanded char cap (`4096`, incl. brace-free) | Yes | Bounds `Σ|pattern_i| × |path|` per path so worst-case isolate work stays small even across large workspaces | Never remove |
| Brace nesting depth cap (`16`) | Yes | Without it, deeply nested `{...}` can overflow the Dart call stack | Switching to an explicit heap stack would replace recursion depth with an explicit node cap |
| Consecutive `*` and `**` collapsing | Yes | Eliminates redundant segment/character wildcards at zero cost | None |
| 1-entry last-path memo in `SearchLineRewriter` | Yes | Avoids re-decoding and re-matching identical consecutive file paths on multi-match `grep` output | None (trivial 5-line check beside existing `_lastPath`) |
| Worker isolate with timeout | No | Bounded linear matcher keeps worst-case per-path work small without isolate overhead | Measured CPU stall on a workspace with bounded globs |
| Global compiled glob cache | No | Each `grep`/`find` constructs one `GlobMatcher`; caching adds state ownership without benefit | Profiling showing glob compilation dominates search latency |

## Risks / Trade-offs

- **Legitimate globs with >256 brace combinations or >4096 total expanded chars are rejected** → 256 combinations covers practical multi-extension/directory globs (e.g. 4×4×4×4) while keeping worst-case per-path work small; the exact error message tells the model which cap was hit so it can simplify the glob.
- **Residual bounded cost on very large workspaces with adversarial filenames** → Per-call glob work is bounded by `<= 4096 * |path|` steps * number of `rg` output paths (about 2x10^10 steps worst case for 50k adversarially named files, far less for real filenames). This eliminates exponential hangs and is cancellable between output chunks in both direct and job modes (D3.3).
- **Deliberate edge-case changes vs old `RegExp` compiler** → `a{**,b}c` treats non-segment `**` as single-segment `*`, `[z-a]` matches nothing instead of throwing, `x[/]y` does not match `x/y`, and brace-balance checks skip `[...]` so `[{]x{a,b}` expands `{a,b}`; all four are documented and covered by unit tests, while all existing tests in `test/tools/glob_match_test.dart` pass unchanged.

## ADRs

- **In force, constraining this change:** ADR 0004 (Dart-native engine, no Rust core; keep blocking CPU work off engine event loops, satisfied here by bounding per-path work via tight expansion caps).
- **To record during apply:** none.
