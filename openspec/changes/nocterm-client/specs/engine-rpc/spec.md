# Spec Delta

## ADDED Requirements

### Requirement: Additive v1 fields in hello
`hello` SHALL keep `protocol: 1` and add `effort` (the selection in force, or null), `selection` (the selection counter), `models` (the model ids the backend lists), `efforts` (the effort vocabulary) and `sensorium` (`{maxTokens}`, the current configuration's cap). A v1 client that ignores unknown fields SHALL work unchanged.

#### Scenario: Hello fields
- **WHEN** an engine starts with `--model gpt-6.1-sol --effort high`
- **THEN** `hello` has `protocol: 1`, `model: gpt-6.1-sol`, `effort: high`, `efforts` listing `none`, `minimal`, `low`, `medium`, `high`, `xhigh`, the backend's model ids, and `sensorium.maxTokens`

#### Scenario: Line client ignores new fields
- **WHEN** the line client receives a `hello` with the new fields and then a permission `prompt` whose `choices` include `allow-session`
- **THEN** it prints its existing menu `1) allow  2) deny`, and typing `2` sends `answer` with `deny`

### Requirement: Permission prompts carry their choices
A `prompt` item SHALL carry `choices`: the answers the engine accepts, in display order. A permission prompt offers `allow`, `allow-session` (only when a session grant can be formed for the call) and `deny`. A `bash` permission prompt with `allow-session` also carries `grant` `{kind: prefix, argv, proposed, program}`, where `program` is the canonical program path the grant would bind; a file tool prompt with it carries `grant` `{kind: path, tool, path}`.

#### Scenario: Prefix grant offered
- **WHEN** a POSIX-shell session prompts for `bash` `dart test test/a_test.dart`
- **THEN** the item has `choices` `["allow","allow-session","deny"]` and `grant` `{kind: prefix, argv: ["dart","test","test/a_test.dart"], proposed: 2, program: "/usr/lib/dart/bin/dart"}`

#### Scenario: No grant for a chained command
- **WHEN** the prompt is for `bash` `dart format . && dart test`
- **THEN** `choices` is `["allow","deny"]` and there is no `grant`

### Requirement: Questions carry choices and free text
A question SHALL carry its own choices and `allow_text`, whether it accepts typed text; an empty choice list always has `allow_text: true`. A relayed child question SHALL keep both.

#### Scenario: Question with choices and free text
- **WHEN** the model asks a question with choices `main` and `dev` and `allow_text: true`
- **THEN** the item has `choices` `["main","dev"]` and `allow_text: true`, and `answer` with text `release` is accepted

### Requirement: Answer with a grant scope
`answer` SHALL accept an optional `prefix` (a word count) with `allow-session` for a prefix grant. The engine refuses an answer whose `prefix` is missing, below the proposed count or longer than the call's argv, and the prompt stays open. `allow-session` for a prompt that did not offer it SHALL be refused the same way.

#### Scenario: Prefix answer
- **WHEN** the client answers `allow-session` with `prefix: 2` for `dart test test/a_test.dart`
- **THEN** the reply is `ok`, the call runs, and later calls of `dart test` with more words are allowed for this engine run under a `prefix` grant

#### Scenario: Prefix too long
- **WHEN** the client answers `allow-session` with `prefix: 5` for a 3-word command
- **THEN** the reply is `error` with `prefix must be 2-3 words`, and the prompt stays open

### Requirement: Select model and effort
`select {model?, effort?}` SHALL change the selection used by the next exchange admitted. A field that is absent stays unchanged, and `effort: null` selects the provider default. Each accepted `select` raises the `selection` counter. The reply carries the resulting `model`, `effort`, `selection` and capacity. A model the backend did not list, or an effort outside the vocabulary, SHALL be refused, and the selection stays unchanged.

#### Scenario: Select while idle
- **WHEN** the engine is idle on `medium` and the client sends `select {effort: "high"}`
- **THEN** the reply carries `effort: high`, and the next exchange's steps record `effort: high`

#### Scenario: Unknown model
- **WHEN** the client sends `select {model: "gpt-0"}`
- **THEN** the reply is `error` with `model gpt-0 is not available`, and the selection is unchanged

### Requirement: Selection while a turn runs
A `select` with a `model` while an exchange runs SHALL be refused with `cannot switch model while a turn runs`; an effort-only `select` is accepted at any time.

#### Scenario: Model switch while a turn runs
- **WHEN** an exchange is running and the client sends `select {model: "gpt-6.3-astra"}`
- **THEN** the reply is `error` with `cannot switch model while a turn runs`, and the selection is unchanged

#### Scenario: Effort while a turn runs
- **WHEN** an exchange is running on `medium` and the client sends `select {effort: "high"}`
- **THEN** the reply carries `effort: high`, the running exchange's later steps still record `medium`, and the next exchange's steps record `high`

### Requirement: Model switch checks
For a new model the engine SHALL resolve the effective context window and compaction policy as it does for a request, qualified by provider and route. It SHALL refuse a model whose provider or route differs from the session's, and a switch while the current context's selected native compaction boundary was made under another model.

#### Scenario: Select a model
- **WHEN** the client selects a listed model with a different context window and the history holds no compaction boundary
- **THEN** the reply carries the new model and a full status with its window, the new selection counter and the committed offset, no separate `compaction_status` follows, and the next exchange's steps record the new model

#### Scenario: Compacted under another model
- **WHEN** the current context's selected compaction boundary was made under `gpt-6.1-sol` and the client selects another model
- **THEN** the reply is `error` with `cannot switch model: history is compacted under gpt-6.1-sol; start a new session`, and the selection is unchanged

### Requirement: Selection checked at submit
Each `submit` SHALL check the selection against the committed history again before admission, and refuse with the same message when the history no longer fits, admitting nothing.

#### Scenario: Submit after a rewind invalidates a switch
- **WHEN** the selected model was accepted, then a rewind leaves a selected compaction boundary made under `gpt-6.1-sol`, and the client sends `submit`
- **THEN** the reply is `error` with `cannot switch model: history is compacted under gpt-6.1-sol; start a new session`, nothing is admitted, and the selection is unchanged

### Requirement: Status names its selection
Every `compaction_status`, including the one after an exchange ends and the one in a snapshot, SHALL carry the `selection` counter and the committed journal offset it was computed for, and SHALL be produced in the output pump's serialized order. The exchange-end status stays droppable. A `select` reply SHALL carry the status of its own selection, and no separate status follows it.

#### Scenario: Status from an exchange that ended after a switch
- **WHEN** an effort-only `select` raised the counter to 4 while exchange `x-00000012` ran, and that exchange's end produces a `compaction_status`
- **THEN** that status carries the counter value it was computed for, and the `select` reply itself carries a status with selection 4

#### Scenario: Two statuses for one selection
- **WHEN** two `compaction_status` events carry selection 4, the first at offset 9,000 and the second at offset 9,400
- **THEN** the second carries the greater offset, and the snapshot after them carries selection 4 and offset 9,400

### Requirement: Reasoning items across a model switch
The request builder SHALL leave out an opaque reasoning item of a step recorded under another model, whatever else in its lineage differs, and keep that step's messages, calls and outputs. With no compaction boundary this applies when the step's provider, route or model differs from the request's; at or after a boundary, when its model differs and its provider and route match. A step with no recorded model counts as differing.

#### Scenario: Earlier reasoning under another model
- **WHEN** steps recorded under `gpt-6.1-sol` hold reasoning items and the next exchange runs under another model of the same route
- **THEN** the request holds those steps' messages, calls and outputs and none of their reasoning items

#### Scenario: Model switch after an instruction change
- **WHEN** step 4 was recorded under `gpt-6.1-sol` with instruction digest `a1`, the workspace instructions then change to digest `b2`, the user selects another model on the same route, and no compaction boundary exists
- **THEN** the next request holds none of step 4's reasoning items, and is not refused

### Requirement: Steer command
`steer {id, text, exchange}` SHALL be accepted as defined by the turn-steering capability. Its reply is `admitted`, or the recorded state for a known id whatever the exchange's state, or an `error` for a collision, an idle engine, a stale exchange or a full steer queue. A failed admission append stops the engine as any storage failure does.

#### Scenario: Steer reply
- **WHEN** the client steers the running exchange with a new id
- **THEN** the reply is `{to: <id>, ok: true, state: admitted}`

#### Scenario: Over-long steer line
- **WHEN** the `steer` line is larger than 1 MiB
- **THEN** the reply is `error` with `line too long (limit 1 MiB)`, and nothing is admitted

### Requirement: Ready for the next submit
The engine SHALL accept a `submit` sent after the client has received the update that completes the previous exchange's request: the running flag clears in the same synchronous step that follows the completion record, before any later command is read.

#### Scenario: Submit right after completion
- **WHEN** the client sends `submit` as soon as it receives the update marking the previous request `completed`
- **THEN** the reply is `admitted`, never `busy`

### Requirement: Bounded result reads
`result {id, handle, from, lines}` SHALL return raw lines of a stored result whose handle is the `result.handle` of a call node in the current tree. The engine SHALL keep reading other commands while a read runs, and reply when it is done. The reply carries `lines` (a list of strings), `from`, `to` and `total`. The page is read below the model-facing composer: it holds no paging line or result header. Any other handle SHALL be refused without reading a file.

#### Scenario: Tail of a result
- **WHEN** the client asks for `from: -4, lines: 4` of a 120-line result
- **THEN** the reply holds lines 117 to 120 as four strings, `from: 117`, `to: 120` and `total: 120`

#### Scenario: Interrupt during a long read
- **WHEN** a `result` read of a large result is running and the client sends `interrupt`
- **THEN** while the read is held at a test file gate, the `interrupt` reply is written, and the read's reply follows only after the gate is released

#### Scenario: Client stops reading output
- **WHEN** the client stops reading the engine's output while a permission prompt opens and four `result` reads complete
- **THEN** command reading pauses once queued reliable bytes pass 1 MiB, the prompt and the four replies stay queued, none is dropped or split, and all are delivered in order when the client reads again

#### Scenario: Too many reads
- **WHEN** 4 `result` reads are running and a fifth arrives
- **THEN** while the four reads are held at a test file gate, the fifth's refusal `busy: too many result reads` is written, and an `interrupt` sent next is answered before any read is released

#### Scenario: Handle not in the tree
- **WHEN** the client asks for a handle that no call node's `result.handle` holds
- **THEN** the reply is `error` with `unknown result handle`, and no file is read

### Requirement: Result read limits
A `result` reply SHALL hold at most `lines` lines, capped at 400, and its JSON-encoded `lines` array SHALL be at most 64 KiB, ending only at a line end. A negative `from` counts from the end and is clamped to line 1. An empty result returns no lines and `total: 0`.

#### Scenario: Tail longer than the result
- **WHEN** the client asks for `from: -4, lines: 4` of a 2-line result
- **THEN** the reply holds both lines, `from: 1`, `to: 2` and `total: 2`

#### Scenario: Byte cap
- **WHEN** the client asks for 400 lines from line 1 and the first 300 lines take 64 KiB
- **THEN** the reply ends at the last whole line whose encoding fits in 64 KiB, and `to` names it, so the next read starts at `to + 1`

#### Scenario: Escaping counts
- **WHEN** a result's lines are full of control characters, so their JSON encoding is six times their raw size
- **THEN** the encoded `lines` array is still at most 64 KiB

#### Scenario: Empty result
- **WHEN** the client asks for any range of an empty result
- **THEN** the reply holds no lines and `total: 0`

### Requirement: Result read ranges and long lines
A single line too long for the cap SHALL be returned cut at a character boundary so that the whole encoded `lines` array, brackets and quotes included, stays within 64 KiB, with `cut: true`; the next line starts the next read. The engine SHALL read the file in chunks and SHALL NOT hold more of an overlong line than the reply keeps. `lines` below 1 or `from` equal to 0 SHALL be refused with `invalid range`. A positive `from` past the last line returns no lines and the `total`.

#### Scenario: Overlong line
- **WHEN** line 3 of a result is 200 KiB and the client asks for `from: 3, lines: 2`
- **THEN** the reply holds one string, the start of line 3, with `cut: true`, `from: 3` and `to: 3`, and the encoded array `["…"]` is at most 65,536 bytes

#### Scenario: Line much larger than the cap
- **WHEN** line 1 of a result is 50 MiB with no line feed and the client asks for `from: 1, lines: 1`
- **THEN** the reply holds the cut start of line 1 with `cut: true`, and the read holds at most 128 KiB of that line in memory at once

#### Scenario: Invalid range
- **WHEN** the client asks for `from: 0` or `lines: 0`
- **THEN** the reply is `error` with `invalid range`

#### Scenario: Start past the end
- **WHEN** the client asks for `from: 200` of a 120-line result
- **THEN** the reply holds no lines and `total: 120`

### Requirement: Result reads at shutdown
On end of input or a fatal shutdown, the engine SHALL cancel running `result` reads, which stop at their next chunk, and drop their replies.

#### Scenario: Shutdown during a read
- **WHEN** a read of a 2 GiB result is running and the engine's input ends
- **THEN** the read stops at its next chunk, no reply is sent for it, and shutdown goes on

### Requirement: Dismiss command
`dismiss {id, request}` SHALL be accepted as defined by the turn-steering capability, while idle or while an exchange runs.

#### Scenario: Dismiss while a turn runs
- **WHEN** an exchange is running and the client dismisses dropped steer `s5`
- **THEN** the reply is `ok`, and the running exchange is unaffected
