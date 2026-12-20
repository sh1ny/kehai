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
A `prompt` item SHALL carry `choices`: the answers the engine accepts, in display order. A permission prompt offers `allow`, `allow-session` (only when a session grant can be formed for the call) and `deny`. A `bash` permission prompt with `allow-session` also carries `grant` `{kind: prefix, argv, proposed, program, directory}`, naming the canonical program and directory the grant would bind; a file tool prompt with it carries `grant` `{kind: path, tool, path}`.

#### Scenario: Prefix grant offered
- **WHEN** a POSIX-shell session prompts for `bash` `dart test test/a_test.dart`
- **THEN** the item has `choices` `["allow","allow-session","deny"]` and `grant` `{kind: prefix, argv: ["dart","test","test/a_test.dart"], proposed: 2, program: "/usr/lib/dart/bin/dart", directory: "/home/u/src/kehai"}`

#### Scenario: No grant for a chained command
- **WHEN** the prompt is for `bash` `dart format . && dart test`
- **THEN** `choices` is `["allow","deny"]` and there is no `grant`

### Requirement: Grant directory always present
A prefix `grant` item SHALL carry the canonical working directory the engine resolved, also when the call gave no `cwd`.

#### Scenario: Directory reached through a link
- **WHEN** on a POSIX shell the session's working directory is the link `/home/u/kehai` to `/srv/src/kehai`, and a `bash` call without `cwd` running the simple command `dart test test/a.dart` prompts, its program resolving to an executable outside the workspace, so a prefix grant is offered
- **THEN** the `grant` item's `directory` is the canonical `/srv/src/kehai`

### Requirement: Questions carry choices and free text
A question SHALL carry its own choices and `allow_text`, whether it accepts typed text; an empty choice list always has `allow_text: true`. A relayed child question SHALL keep both.

#### Scenario: Question with choices and free text
- **WHEN** the model asks a question with choices `main` and `dev` and `allow_text: true`
- **THEN** the item has `choices` `["main","dev"]` and `allow_text: true`, and `answer` with text `release` is accepted

### Requirement: Grant answers only for permission prompts
Grant handling SHALL apply only to permission prompts: `prefix` is checked only for a command grant, a path grant takes no word count, and an answer to a question keeps its question meaning whatever its text.

#### Scenario: Free-text answer that reads like a grant
- **WHEN** a question with `allow_text: true` is answered with the text `allow-session`
- **THEN** the reply is `ok`, the model receives `allow-session` as the answer, and no grant is created

#### Scenario: Relayed question choice named like a grant
- **WHEN** a child's relayed question offers the choice `allow-session` and the user picks it
- **THEN** the answer is relayed to the child as that choice, and no grant is created

#### Scenario: Path grant without a word count
- **WHEN** a `write` prompt that offers a path grant is answered `allow-session` with no `prefix`, the resolved target is unchanged, a grant slot is free, nothing cancels the call, and its `running` record commits
- **THEN** the answer is accepted with an `ok` reply although it carries no `prefix`, and the file grant is installed only when that record commits

### Requirement: Answer with a grant scope
`answer` SHALL accept an optional `prefix` (a word count) with `allow-session` for a prefix grant. The engine refuses an answer whose `prefix` is missing, below the proposed count or longer than the call's argv, and the prompt stays open. `allow-session` for a permission prompt that did not offer it SHALL be refused the same way.

#### Scenario: Prefix answer
- **WHEN** the client answers `allow-session` with `prefix: 2` for the three-word command `dart test test/a_test.dart`
- **THEN** the reply is `ok`, the call runs under a `prefix` grant for `dart test`, and a later `dart test test/b_test.dart` is allowed for this engine run without a prompt

#### Scenario: Whole-command answer is exact
- **WHEN** the client answers `allow-session` with `prefix: 2` for the two-word command `dart test`
- **THEN** the call runs under an `exact` grant, and a later `dart test test/a_test.dart` opens a prompt

#### Scenario: Prefix too long
- **WHEN** the client answers `allow-session` with `prefix: 5` for a 3-word command
- **THEN** the reply is `error` with `prefix must be 2-3 words`, and the prompt stays open

### Requirement: Child models after a switch
After a live model switch, a child launch SHALL resolve its role from the exchange's model as parent model: an inherited role and an unmapped alias take that model, an unmapped alias with the existing fallback note, and a role alias mapped in `agentModels` SHALL keep its configured model. Effort SHALL come from the launching exchange.

#### Scenario: Three roles after a switch
- **WHEN** the model was switched to `m2` before the exchange, `reviewer` is mapped to `m3`, and the exchange launches an inherited child, a `reviewer` child and an unmapped `scout` child
- **THEN** they run on `m2`, `m3` and `m2` with the fallback note, all with the exchange's effort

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
- **WHEN** the engine has accepted model `gpt-6.3-astra`, a rewind leaves a selected compaction boundary made under `gpt-6.1-sol`, and the client sends a valid `submit` with a new id and the current turn
- **THEN** the reply is `error` with `cannot switch model: history is compacted under gpt-6.1-sol; start a new session`, nothing is admitted, and the selection is unchanged

#### Scenario: Rewind committing while a submit checks
- **WHEN** the selected model is `gpt-6.3-astra`, a rewind has passed its queue-head decision and its flush is held at a test gate, a `submit` with a new id passes its checks against the tree before the rewind, the flush then completes, and the admission reaches the queue head
- **THEN** the admission's own decision admits nothing: when the restored history stays compatible with `gpt-6.3-astra`, it refuses the `submit` as stale because the turn changed; when the restored selected boundary was made under `gpt-6.1-sol`, it refuses with the model message

#### Scenario: Rewind leaves a compatible boundary
- **WHEN** the selected model is `gpt-6.1-sol`, a rewind leaves a compatible selected boundary made under that model, the engine is idle and a valid `submit` with a new id and the current turn arrives
- **THEN** the submit is admitted and no model-incompatibility error is returned

### Requirement: Status names its selection
Every `compaction_status`, including the one after an exchange ends and the one in a snapshot, SHALL carry the `selection` counter and the committed journal offset it was computed for, and SHALL be produced in the output pump's serialized order. The exchange-end status stays droppable. A `select` reply SHALL carry the status of its own selection, and no separate status follows it.

#### Scenario: Switch accepted before the exchange ends
- **WHEN** an effort-only `select` raised the counter to 4 while exchange `x-00000012` ran, the exchange ends, and the pump materializes its exchange-end status before any further selection change
- **THEN** the exchange-end status carries selection 4 and the offset committed when the pump captured the tree

#### Scenario: Switch accepted while a status is being written
- **WHEN** the exchange-end status has captured selection 3 and offset 8,200 and its write is held at a test gate, and an effort-only `select` is then accepted
- **THEN** the `select` reply waits behind the status in the output, and when the gate opens the wire holds the status `(3, 8200)` and then the reply `(4, 8200)` or later

#### Scenario: Two statuses for one selection
- **WHEN** two `compaction_status` events carry selection 4, the first at offset 9,000 and the second at offset 9,400, and a replacement snapshot captures the tree before any further commit or selection change
- **THEN** the second carries the greater offset, and the snapshot carries selection 4 and offset 9,400

#### Scenario: Commit between a status and a replacement snapshot
- **WHEN** a `compaction_status` carries selection 4 and offset 9,400, a background job commits a record advancing the committed journal length to 9,600, and a replacement snapshot captures the tree before any further commit or selection change
- **THEN** the snapshot and its compaction status carry selection 4 and offset 9,600, and the snapshot tree includes the background job's committed change

#### Scenario: Selection changes while an exchange-end status waits in the pump
- **WHEN** an earlier output batch's flush is held, an exchange ends with selection 4 current and queues its exchange-end status, an effort-only `select` raises the counter to 5 before that status is materialized, and the flush is released without a resync or further selection change
- **THEN** the exchange-end status carries selection 5, its capacity and policy are computed for selection 5, and its offset is the committed journal length captured with its tree

#### Scenario: Exchange-end status discarded before materialization
- **WHEN** an earlier output flush is held, an exchange ends with selection 4 and committed journal length 9,400, droppable overflow discards its queued exchange-end status before materialization, a background job commits a record advancing the journal length to 9,600, and the flush is released without another commit or selection change
- **THEN** no separate exchange-end status is delivered, and the replacement snapshot and its compaction status carry selection 4 and offset 9,600, with the background job's committed change in the snapshot tree

### Requirement: Reasoning items across a model switch
The request builder SHALL leave out an opaque reasoning item of a step recorded under another model, whatever else in its lineage differs, and keep that step's messages, calls and outputs. With no compaction boundary this applies when the step's provider, route or model differs from the request's; at or after a boundary, when its model differs and its provider and route match. A step with no recorded model counts as differing.

#### Scenario: Earlier reasoning under another model
- **WHEN** steps recorded under `gpt-6.1-sol` hold reasoning items and the next exchange runs under another model of the same route
- **THEN** the request holds those steps' messages, calls and outputs and none of their reasoning items

#### Scenario: Model switch after an instruction change
- **WHEN** step 4 was recorded under `gpt-6.1-sol` with instruction digest `a1`, the workspace instructions then change to digest `b2`, the user selects another model on the same route, and no compaction boundary exists
- **THEN** the next request holds none of step 4's reasoning items, and is not refused

### Requirement: Steer command
`steer {id, text, exchange, request}`, where `request` is the id of the submit that started the exchange, SHALL be accepted as defined by the turn-steering capability. Every reply to a framed and parsed steer SHALL be addressed to its id, as Steer replies lists; a line over the limit cannot be parsed, so its error stays unaddressed, as for any command. A failed admission append stops the engine as any storage failure does.

#### Scenario: Steer reply
- **WHEN** the client steers the running exchange with a new id
- **THEN** the reply is `{to: <id>, ok: true, state: admitted}`

#### Scenario: Steer for an exchange that stopped
- **WHEN** steer `s3` is reserved for `x-00000012` and the exchange is no longer running when its admission reaches the queue head, and a resync follows
- **THEN** the reply is `{to: s3, ok: true, state: failed, reason: dropped: stale exchange}`, `meta/requests/s3` holds that state, and after the resync the client does not list `s3` under Alt+U while its text is in the draft

#### Scenario: Admission refused by a closed writer
- **WHEN** steers `s1` and `s2` are outstanding and `s2`'s admission is refused because the writer is closed
- **THEN** the engine sends `{type: error, to: s2, message: <message>}`, `s1`'s reply is unaffected, the client returns `s2`'s text to the draft, and `s1` stays pending

#### Scenario: Over-long steer line
- **WHEN** the `steer` line is larger than 1 MiB and its `id` comes after the first 1 MiB
- **THEN** the reply is an unaddressed `error` with `line too long (limit 1 MiB)`, the rest of the line is discarded, and nothing is admitted

### Requirement: Steer replies
A `steer` reply SHALL be `admitted`; `failed` with `dropped: stale exchange` when the admission recorded a stale drop; the recorded state for a known id whatever the exchange's state; or an `error` for a collision, an idle engine, a stale exchange, a full steer queue or a writer that refused the admission.

#### Scenario: Known id after its exchange ended
- **WHEN** `s1` was delivered and the exchange ended, and `s1` is sent again with the same fingerprint
- **THEN** the reply is `{to: s1, ok: true, state: completed}` with the recorded outcome

### Requirement: Ready for the next submit
The engine SHALL accept a `submit` sent after the client has received the update that completes the previous exchange's request: the running flag clears in the same synchronous step that follows the completion record, before any later command is read.

#### Scenario: Submit right after completion
- **WHEN** the client sends `submit` as soon as it receives the update marking the previous request `completed`
- **THEN** the reply is `admitted`, never `busy`

### Requirement: Bounded result reads
`result {id, handle, from, lines}` SHALL return raw lines of a stored result whose handle is the `result.handle` of a call node in the current tree. The engine SHALL keep reading other commands while a read runs, and reply when it is done. The reply carries `lines` (a list of strings) and `total`, and its range in `from` and `last`. The page is read below the model-facing composer: it holds no paging line or result header. Any other handle SHALL be refused without reading a file.

#### Scenario: Tail of a result
- **WHEN** the client asks for `from: -4, lines: 4` of a 120-line result whose lines are each under 100 bytes
- **THEN** the reply holds lines 117 to 120 as four strings, `from: 117`, `last: 120` and `total: 120`

#### Scenario: Interrupt during a long read
- **WHEN** a `result` read of a large result is running and the client sends `interrupt`
- **THEN** while the read is held at a test file gate, the `interrupt` reply is written, and the read's reply follows only after the gate is released

#### Scenario: Client stops reading output
- **WHEN** the client stops reading with 1,000 KiB of reliable output already queued, a `result` reply of 60 KiB completes outside command handling, and a command line is waiting in the engine's input
- **THEN** command reading is paused when the reply is queued, before that command is dispatched; nothing is dropped or split; and when the client reads again, the output arrives in order and command reading resumes

#### Scenario: Too many reads
- **WHEN** 4 `result` reads with ids `p1` to `p4` are running and a fifth arrives with the unused id `p5`
- **THEN** while the four reads are held at a test file gate, the fifth's refusal `busy: too many result reads` is written, and an `interrupt` sent next is answered before any read is released

#### Scenario: Handle not in the tree
- **WHEN** the client asks for a handle that no call node's `result.handle` holds
- **THEN** the reply is `error` with `unknown result handle`, and no file is read

#### Scenario: Completed reads remain charged while output stalls
- **WHEN** the output sink's flush is held, eight result reads complete in two successive groups of four, each reply holding 60 KiB of encoded lines, and the total reliable output remains below 1 MiB
- **THEN** all eight replies remain charged to reliable output, at most four reads ran concurrently, and releasing the sink writes each reply exactly once without a busy refusal

### Requirement: Asynchronous output pauses command reading
When a producer outside command handling, such as a `result` reply or a prompt, takes queued reliable output above 1 MiB, the engine SHALL pause command reading at once, before another command is dispatched, and SHALL resume it when reliable output falls back to 1 MiB or less. Exactly 1 MiB SHALL NOT pause reading. Nothing SHALL be dropped or sent twice.

#### Scenario: Asynchronous result crosses the reliable-output threshold
- **WHEN** the output flush is held, reliable output is just below 1 MiB, no command is being handled, an asynchronous `result` completion takes reliable output above 1 MiB, and another valid command arrives before the flush is released
- **THEN** command reading is paused before that command is dispatched, the result reply is kept and written exactly once, reading resumes when reliable output falls back to 1 MiB or less, and the waiting command is dispatched exactly once

#### Scenario: Output exactly at the threshold
- **WHEN** the output flush is held and an asynchronous reply brings reliable output to exactly 1 MiB, and in a second run to 1 MiB plus one byte, with a command waiting in each
- **THEN** in the first run reading is not paused and the command is dispatched; in the second, reading is paused and the command is dispatched only after the flush brings output back to 1 MiB or less

#### Scenario: Initial snapshot reservation at the threshold
- **WHEN** the initial snapshot's flush is held with its 32,768-byte reservation charged, 992 KiB of other reliable output is charged, and a command is waiting; then one more reliable byte is charged
- **THEN** at exactly 1 MiB charged, command reading stays enabled and the command is dispatched; once the extra byte is charged, reading pauses until the flush brings the charge back to 1 MiB or less

### Requirement: Output failure stops the engine
When writing or flushing RPC output fails, the engine SHALL treat the output channel as permanently failed, which is distinct from relief: it SHALL stop dispatching commands whether or not reading was paused, SHALL admit no command read after the failure, and SHALL shut down, release the session lock and exit 1 without waiting for input EOF or for delivery through the failed sink. Records already committed follow the existing recovery rules.

#### Scenario: Output failure while command reading is paused
- **WHEN** reliable output exceeds 1 MiB, command reading is paused, a valid steer is waiting on the still-open input connection, and the output sink fails during its flush
- **THEN** clearing the pump's counters does not resume command dispatch, the waiting steer is not admitted, and the engine shuts down and releases the session lock without waiting for input EOF or another successful output flush

#### Scenario: Output failure while command reading is enabled
- **WHEN** reliable output is below 1 MiB, command reading is enabled, the output sink fails during a flush, and a valid `select` arrives on the still-open input connection afterwards
- **THEN** the `select` is not dispatched and the selection is unchanged, and the engine shuts down and releases the session lock without waiting for input EOF
### Requirement: Engine exit skips its failed output
When the RPC output channel has failed permanently, `kehai rpc` SHALL report that destination as abandoned through CLI finalization, and the executable entry point SHALL NOT flush or otherwise await it again; it SHALL flush only healthy destinations, then exit with the engine's status. An engine whose output did not fail keeps the ordinary final flush.

#### Scenario: Final RPC flush fails after input EOF
- **WHEN** `kehai rpc` runs through the executable's finalization with a fake standard output, standard input reaches EOF, the pump's final flush fails, and any later flush of that fake standard output would stay pending forever
- **THEN** the session lock is released, the entry point attempts no further flush of standard output, flushes only standard error, and the injected process exit is called with status 1

#### Scenario: Startup failure output fails
- **WHEN** `kehai rpc` runs through the executable's finalization, startup fails before the server runs (for example the session lock is held), the fatal reply's write to the fake standard output fails, and any later flush of it would stay pending forever
- **THEN** the startup failure path reports standard output as abandoned, the entry point attempts no further flush of it, and the injected process exit is called with a nonzero status

#### Scenario: Clean RPC exit keeps its final flush
- **WHEN** `kehai rpc` reaches input EOF and its final pump flush succeeds
- **THEN** the entry point flushes standard output and standard error and the injected process exit is called with status 0
### Requirement: Failed result read is addressed
While the connection remains open and the read has not already timed out, a `result` task that fails to open or read its result file SHALL send exactly one `error` addressed to the read's id, with the failure reason, and release its engine read slot; after a timeout the failure sends nothing and only releases the slot when the task stops. It SHALL NOT send a partial page or fail the session for it; shutdown cancellation and fatal storage failures are unchanged.

#### Scenario: File read fails after dispatch
- **WHEN** four valid result reads are running, the connection remains open, the first read fails on its second file chunk after command dispatch has returned but before its deadline, and the other three reads complete successfully before their deadlines
- **THEN** exactly one error addressed to the first read's id names the read failure, no page is sent for that id, the other three replies arrive normally, and another result read can start without a busy refusal

#### Scenario: File failure after the timeout
- **WHEN** read `p1` times out while its file operation is blocked, the timeout error is sent, and that operation subsequently fails while the connection remains open
- **THEN** no second reply is sent for `p1`, its underlying slot is released when the task stops, and a fresh read can use that slot

### Requirement: Result read deadline
Each `result` read SHALL have a 10-second deadline on the engine's injected clock. On expiry the engine SHALL send one `error` addressed to the read's id, `result read timed out`, cancel the read and drop any later page or failure from it. The read SHALL keep its slot until its task stops, so no fifth underlying read starts. Only advancing that clock by 10 seconds expires a read: a scenario that holds a read at a file gate without advancing the clock that far never reaches its deadline.

#### Scenario: Read stalls past the deadline
- **WHEN** a `result` read is held at a test file gate for 10 seconds on the engine's fake clock
- **THEN** exactly one `error` with `result read timed out` is sent for its id, and while the gate stays closed the read still occupies one of the 4 slots

#### Scenario: Late completion after the timeout
- **WHEN** the gate of a timed-out read is released and its page completes
- **THEN** no page and no second reply is sent for that id, and its slot is released

#### Scenario: Four stalled reads and another request
- **WHEN** four reads `p1` to `p4` have timed out with their file gates still closed and a fifth `result` arrives with the unused id `p5`
- **THEN** it is refused with `busy: too many result reads`, no fifth file read starts, and other commands are answered

### Requirement: Full grant table marked on the prompt
A prompt's `grant` SHALL carry `table: full` when no slot was free, reservations counted, as the engine built the prompt.

#### Scenario: Prompt with a full table
- **WHEN** 255 grants are installed and one reservation is outstanding as a `bash` prompt is built on a POSIX shell for the simple command `dart test test/a.dart`, with its program resolving to an executable outside the workspace and its working directory inside the workspace, so a prefix grant is offered
- **THEN** its `grant` carries `table: full`, and the choice is still offered

### Requirement: Steer text per step bounded
The texts of the steers queued or reserved for one exchange SHALL total at most 512 KiB of UTF-8; a steer that would pass it SHALL be refused with `steers too large for one step (limit 512 KiB)`, recording nothing.

#### Scenario: Two large steers
- **WHEN** steer `s1` of 300 KiB is admitted and remains queued when a valid steer `s2` of 300 KiB with a new id arrives for the same running exchange
- **THEN** `s2` is refused with `steers too large for one step (limit 512 KiB)`, nothing is recorded for it, and the client returns its text to the draft

#### Scenario: Attachment releases the steer byte allowance
- **WHEN** the running exchange has attached steer `s1` of 300 KiB to a step, no other steer is queued or reserved, and a valid steer `s2` of 300 KiB with a new id arrives before the exchange ends
- **THEN** `s2` is admitted for a subsequent step, and no `steers too large for one step` error is returned

### Requirement: Empty result pages
An empty page SHALL have `lines: []`, `from` equal to the requested start and `last` equal to `from - 1`; an empty result returns `from: 1`, `last: 0` and `total: 0`. Paging ends when `last` is at least `total`.

#### Scenario: Start past the end
- **WHEN** `result` reads `from: 200` of a 120-line result
- **THEN** the reply has `lines: []`, `from: 200`, `last: 199` and `total: 120`

#### Scenario: Empty result
- **WHEN** `result` reads a result with no lines
- **THEN** the reply has `lines: []`, `from: 1`, `last: 0` and `total: 0`

### Requirement: Result replies correlated by id
A `result` command SHALL carry a request id of 1–128 characters from `A-Z a-z 0-9 _ . : -`, as for `submit`; any other id SHALL be refused with `malformed result: id must be 1-128 characters of A-Z a-z 0-9 _ . : -`, echoing no part of it. A successful reply, and an error for a valid id not in use, SHALL carry the command's id in `to`, a success also its page range in `from` and `last`; an id-in-use refusal is addressed to `result` instead (*Result ids in use*).

#### Scenario: Same range on different handles
- **WHEN** a client sends `r7` for handle `h1` and `r8` for handle `h2` (any distinct ids), both lines 1 to 40 of 40-line results whose lines are each under 100 bytes
- **THEN** each reply carries its own `to`, and each fills only its own card

#### Scenario: Longest accepted id
- **WHEN** a `result` command carries an unused id of 128 allowed characters, names a readable result in the current tree, has an available read slot and completes successfully
- **THEN** the reply carries it in `to`, and its fields other than `lines` take under 384 bytes

#### Scenario: Overlong id
- **WHEN** a `result` command carries a 300-character id
- **THEN** it is refused with the malformed-id message, no file is read, and the refusal does not contain the id

#### Scenario: Two reads ending at the same line
- **WHEN** `p1` reads handle `h1` lines 1 to 40 and `p2` reads handle `h2` lines 1 to 40, both results having at least 40 lines each under 100 bytes, and `p2`'s reply arrives first
- **THEN** both replies carry `last: 40`, `p2`'s has `to: p2` and fills only `h2`'s card, and `p1`'s has `to: p1` and fills only `h1`'s card

### Requirement: Fixed reply destinations
`select`, `answer` and `interrupt` replies, and refusals or nonfatal failures of those parsed commands, SHALL be addressed to the command type. A storage failure SHALL stay fatal and a framing error unaddressed.

#### Scenario: Selection refused by destination
- **WHEN** the client sends `select {model: "gpt-0"}`
- **THEN** the refusal is an `error` addressed to `select`

#### Scenario: Interrupt failure addressed
- **WHEN** cancelling the running exchange throws a nonfatal error
- **THEN** the engine writes an `error` addressed to `interrupt` naming the failure and keeps serving

### Requirement: Result ids in use
A `result` whose id is a command type name, or equals the id of a `result` read still running or of an admitted request not yet ended, SHALL be refused with `result id <id> in use`, addressed to `result`, and the other operation SHALL be unaffected. Clients SHALL keep a read's id distinct from every other outstanding operation until its reply has arrived.

#### Scenario: Fixed destination as a result id
- **WHEN** a client sends `result` with id `answer` while an answer is open
- **THEN** the read is refused with `result id answer in use`, addressed to `result`, and the answer's reply is unaffected

#### Scenario: Result id equal to a running submit
- **WHEN** submit `p1` is admitted and running and a `result` with id `p1` arrives
- **THEN** the read is refused with `result id p1 in use`, and `p1`'s updates and replies are unchanged

#### Scenario: Id reused while a read runs
- **WHEN** a client sends `result` with id `p1` while an earlier `p1` read is still running, that earlier read has not timed out, and its file operation subsequently succeeds before its deadline
- **THEN** the second command receives exactly one `error` with `to: result` and `result id p1 in use`; the original read remains outstanding and subsequently receives its successful reply with `to: p1`

### Requirement: Result id checked before capacity
The engine SHALL check a `result` command's id before its read capacity, so a colliding id is refused with `result id <id> in use`, addressed to `result`, even when every read slot is taken. A read that has timed out SHALL keep its id reserved until its task stops, and a client SHALL NOT reuse a timed-out read's id for the rest of the connection, since it cannot learn when the task stops.

#### Scenario: Reused id while every slot is held
- **WHEN** four reads `p1` to `p4` are held at their file gates, a fifth `result` arrives with id `p1`, and the original `p1` file operation succeeds after its gate opens but before its deadline
- **THEN** exactly one refusal `result id p1 in use` is sent, addressed to `result`, no busy refusal is sent, no file operation starts, and the original `p1` completes normally when its gate opens

#### Scenario: Reused id of a timed-out read
- **WHEN** read `p1` has timed out with its file gate still closed, and a `result` with id `p1` arrives
- **THEN** it is refused with `result id p1 in use`, addressed to `result`; once the gate opens and the old task stops, a `result` with id `p1` is admitted

#### Scenario: Fresh id after a timeout
- **WHEN** read `p1` has timed out with its file gate still closed, no other read occupies a slot, and the client sends a valid `result` with the fresh id `p2` for a readable result in the current tree whose file operation succeeds before its deadline
- **THEN** `p2` is admitted and completes while the old `p1` task stays blocked, and no `result id` refusal is sent

### Requirement: Result read limits
A `result` reply SHALL hold at most `lines` lines, capped at 400, and its JSON-encoded `lines` array SHALL be at most 64 KiB, ending only at a line end except for the single cut line of Result read ranges and long lines. The reply's other fields are fixed and not counted in the 64 KiB. A negative `from` counts from the end and is clamped to line 1.

#### Scenario: Tail longer than the result
- **WHEN** the client asks for `from: -4, lines: 4` of a two-line result containing `one` and `two`
- **THEN** the reply holds both lines, `from: 1`, `last: 2` and `total: 2`

#### Scenario: Byte cap
- **WHEN** a result contains 400 lines of exactly 220 ASCII `a` characters each and the client asks for `from: 1, lines: 400`
- **THEN** the reply contains exactly 293 whole lines, with `from: 1`, `last: 293`, `total: 400` and `cut: false`; its JSON-encoded `lines` array occupies 65,340 bytes, adding line 294 would exceed 65,536 bytes, and the next read starts at line 294

#### Scenario: Escaping counts
- **WHEN** a result's lines are full of control characters, so their JSON encoding is six times their raw size
- **THEN** the encoded `lines` array is still at most 64 KiB

#### Scenario: Empty result
- **WHEN** the client asks for any valid range of an empty result
- **THEN** the reply holds no lines and `total: 0`

#### Scenario: Clamped tail exceeds one reply
- **WHEN** the client asks for `from: -4, lines: 4` of a two-line result whose lines each contain 40 KiB of ASCII letters
- **THEN** the first reply holds only line 1, with `from: 1`, `last: 1`, `total: 2` and `cut: false`, and a subsequent read with `from: 2, lines: 1` returns the complete second line with `last: 2` and `cut: false`

### Requirement: Result reader memory
The engine SHALL read a result file in chunks and SHALL hold at most the reply's retained prefix of an overlong line plus one 64 KiB input chunk; the discarded rest of the line SHALL NOT accumulate.

#### Scenario: Line far over the cap
- **WHEN** the client reads a result whose first line is 50 MiB
- **THEN** the reply holds the cut prefix with `cut: true`, and at no point does the reader hold more than that prefix plus one 64 KiB chunk of the line

### Requirement: Result line decoding
The reader SHALL number lines by LF bytes, drop a CR directly before an LF even across input chunks, keep any other CR as content, and decode each line with one incremental UTF-8 decoder that keeps its state across input chunks, turning each malformed sequence into U+FFFD. The 64 KiB limit SHALL apply to the JSON-encoded `lines` array after decoding and escaping. Stored bytes SHALL NOT change.

#### Scenario: Malformed bytes between valid lines
- **WHEN** a result holds `ok`, then a line with bytes `0x61 0xFF 0x62`, then `done`
- **THEN** the reply holds three lines, the second `a\u{FFFD}b`, and the stored file is unchanged

#### Scenario: Character across the cut
- **WHEN** a result's first line is ASCII except for a four-byte character placed so that its encoded bytes would end 2 bytes past the 64 KiB encoded-array limit
- **THEN** the reply ends just before that character, with no partial or replacement character, `cut: true` is set, and the stored file is unchanged

#### Scenario: CRLF split across chunks
- **WHEN** a result holds `one`, CR, LF, `two`, CR, LF, and an injected file reader returns a short read ending right after the first CR, then a read starting with its LF
- **THEN** the reply holds `one` and `two` as lines 1 and 2, the encoded size counts no CR, and the stored file is unchanged

#### Scenario: Standalone CR kept
- **WHEN** a result holds `50%`, CR, `100%`, LF, then `end` and a final CR with no LF
- **THEN** the reply holds two lines, `50%\r100%` and `end\r`, each CR counted in the encoded size as `\r`

#### Scenario: Character across a chunk boundary
- **WHEN** a stored result's first line is 65,533 ASCII bytes followed by LF, its second line consists of one three-byte UTF-8 character followed by LF (so the character starts two bytes before the 65,536-byte boundary of the first input chunk), and the client reads `from: 2, lines: 1`
- **THEN** the reply holds that line with the whole character and no replacement character, with `from: 2`, `last: 2` and `cut: false`

### Requirement: Result read ranges and long lines
A single line too long for the cap SHALL be returned as the longest prefix ending at a Unicode scalar boundary whose JSON-encoded single-element `lines` array, brackets and quotes included, fits within 65,536 bytes, with `cut: true`; the next line starts the next read. `lines` below 1 or `from` equal to 0 SHALL be refused with `invalid range`. A positive `from` past the last line returns no lines and the `total`.

#### Scenario: Overlong line
- **WHEN** line 3 contains exactly 200 KiB of ASCII `a` characters, line 4 contains `done`, and the client asks for `from: 3, lines: 2`
- **THEN** the reply holds exactly one string of 65,532 ASCII `a` characters, with `cut: true`, `from: 3` and `last: 3`, the encoded `lines` array occupies exactly 65,536 bytes, and a subsequent read from line 4 returns `done` whole

#### Scenario: Line much larger than the cap
- **WHEN** line 1 of a result is 50 MiB with no line feed and the client asks for `from: 1, lines: 1`
- **THEN** the reply holds the cut start of line 1 with `cut: true`, and the read holds at most 128 KiB of that line in memory at once

#### Scenario: Invalid range
- **WHEN** the client asks for `from: 0` or `lines: 0`
- **THEN** the reply is `error` with `invalid range`

#### Scenario: Start past the end
- **WHEN** the client asks for `from: 200` of a 120-line result
- **THEN** the reply holds no lines and `total: 120`

#### Scenario: Invalid range on an empty result
- **WHEN** the client asks for `from: 0` or `lines: 0` on a readable empty result in the current tree, using a valid unused id with a read slot available
- **THEN** the reply is an `error` addressed to that id with `invalid range`, and no empty page is returned

### Requirement: Result reads at shutdown
On end of input or a fatal shutdown, the engine SHALL cancel and detach every `result` read, timed-out ones included, drop their replies, and close without awaiting any file call.

#### Scenario: Shutdown during a read
- **WHEN** a read of a 2 GiB result is running and the engine's input ends
- **THEN** the read is cancelled (it stops at its next chunk if one arrives), no reply is sent for it, and shutdown goes on without waiting for it

#### Scenario: End of input with a file gate that never opens
- **WHEN** a `result` read is held at a test file gate that is never released, and the engine's input ends
- **THEN** the engine completes shutdown without the gate being released, and no reply is sent for that read

#### Scenario: Fatal shutdown after a read timed out
- **WHEN** a read timed out and its file gate is still closed, and a fatal journal-storage failure shuts the engine down
- **THEN** shutdown completes without the gate being released, no late page or second reply is sent, and no other `result` read starts

### Requirement: Dismiss command
`dismiss {id, request}` SHALL be accepted as defined by the turn-steering capability, while idle or while an exchange runs. Its `id` SHALL be transport correlation only: `dismiss` is not admitted into `meta/requests`, and its effect depends only on `request`. A client SHALL use a dismiss id that is not a command type name and differs from every other outstanding operation until the dismiss reply arrives or the connection ends; it MAY reuse the id after that.

#### Scenario: One id for two targets
- **WHEN** the client sends `dismiss {id: d1, request: s1}` and, after its reply arrives, `dismiss {id: d1, request: s2}`, both dropped steers
- **THEN** both replies are `ok`, both `s1` and `s2` are dismissed, and `meta/requests` holds no entry `d1`

#### Scenario: Retry after a lost reply
- **WHEN** the connection carrying `dismiss {id: d2, request: s1}` closes before its reply arrives, the engine is started again on the same session, and a client sends `dismiss {id: d2, request: s1}` on the new connection
- **THEN** the retry gets its own `ok` reply, `s1` stays dismissed exactly once, and nothing else changes

#### Scenario: Dismiss while a turn runs
- **WHEN** an exchange is running and the client dismisses dropped steer `s5`
- **THEN** the reply is `ok`, and the running exchange is unaffected

#### Scenario: Dismiss refused while an interrupt is outstanding
- **WHEN** an `interrupt` is outstanding and the client sends `dismiss {id: d3, request: s1}` for a request that is not a dropped steer; in one run the dismiss refusal is written first, in another the interrupt's reply
- **THEN** in both runs the refusal is addressed to `d3` and settles only the dismiss, the interrupt's reply is addressed to `interrupt` and settles only the interrupt, and neither operation is released by the other's reply

### Requirement: Reply destinations never shared
A client SHALL NOT have two operations outstanding whose replies are addressed to the same name, except the line client, whose existing correlation and known gaps the line-client capability states. A durable request or `status` whose id equals a command type name SHALL be sent only while no operation with that fixed destination is outstanding, and the fixed operation SHALL wait in turn. Existing ids equal to command names stay valid.

#### Scenario: Steer named after an outstanding interrupt
- **WHEN** an `interrupt` is outstanding and the client wants to send a `steer` with request id `interrupt`
- **THEN** the steer is held until the interrupt's reply arrives and is then sent; if refused, its refusal is the only reply addressed to `interrupt` at that time, and it returns the steer text to the draft without touching the settled interrupt

#### Scenario: Status of a recorded request named interrupt
- **WHEN** a session recorded by an older client holds request `interrupt` and a client asks its `status` while an `interrupt` is outstanding
- **THEN** the status is sent after the interrupt's reply arrives, its reply is the only one then addressed to `interrupt`, and the request's id and recorded state are unchanged

## MODIFIED Requirements

### Requirement: Signals and client loss
The engine SHALL NOT end or cancel work when it receives SIGINT, since a terminal delivers Ctrl-C to both processes; only `interrupt` cancels. When standard input closes, the engine cancels the running exchange and every live call with reason `shutdown`, closes the session, and exits 0 only when its output shuts down cleanly. An output failure observed before shutdown completes overrides the earlier clean outcome: the engine exits 1 and does not retry delivery through the failed sink.

#### Scenario: Ctrl-C reaches the engine
- **WHEN** the engine process receives SIGINT while an exchange runs
- **THEN** the exchange keeps running until the client sends `interrupt`

#### Scenario: Client exits mid-exchange
- **WHEN** standard input closes while a `bash` call runs in the foreground, and every output flush during shutdown succeeds
- **THEN** the call is recorded `cancelled` with reason `shutdown`, the exchange `cancelled`, the session lock is released, and the engine exits 0

#### Scenario: Output failure after input EOF
- **WHEN** a reliable reply's flush is held, standard input closes, the engine begins shutdown, and the held flush fails before shutdown completes
- **THEN** the engine completes shutdown, releases the session lock, exits 1 rather than 0, and does not retry delivery through the failed sink
### Requirement: Materialization then ordered updates
After `hello`, the engine SHALL send one `snapshot` with the acknowledged tree and its log offset, then, while its update subscription is active, one `update` per committed record in log order with its start offset, except those discarded for a requested or pending resync. Records committed after shutdown cancels the subscription need no update. A client skips updates below the latest snapshot's offset and applies the rest in order, except `rewind`, whose tree the replacement snapshot gives.

#### Scenario: Client tree matches the engine
- **WHEN** a client applies, in journal order, every `update` after the `snapshot` whose offset is at or above the snapshot's offset, through one whole exchange
- **THEN** its tree equals the engine's acknowledged tree at the last offset received

#### Scenario: Shutdown commits after update publication stops
- **WHEN** a running exchange has an admitted steer waiting for an attachment write-gate permit, standard input closes, the engine cancels its committed-update subscription and then the exchange token before the attachment reaches its queue-head check, the steer settlement commits afterwards, and every output flush succeeds
- **THEN** the engine need not send an update for that settlement, no resync is required for its omission, the engine exits 0, and the next writing open exposes the recorded `failed` outcome with reason `dropped: cancelled` without delivering the steer

#### Scenario: Shutdown after the attachment decision
- **WHEN** an attachment listing `s1` has passed its queue-head check, the step record's flush is held, standard input closes, the engine cancels its committed-update subscription and then the exchange token, the held flush is released, and every remaining journal and output flush succeeds
- **THEN** the step and `s1`'s completion commit, neither requires an update or resync after publication stops, the engine exits 0, and the next writing open exposes `s1` as `completed` with the recorded step, never as a dropped steer

#### Scenario: Commit before initial snapshot materialization
- **WHEN** an earlier output flush is held, the engine subscribes to committed updates and queues its initial snapshot, a record commits before the snapshot is materialized, and the flush is released
- **THEN** the snapshot includes that record, its queued update below the snapshot offset is skipped, the next update starting exactly at the snapshot offset is applied, and the client's tree equals the engine's tree without duplicating either record

#### Scenario: Rewind committed
- **WHEN** a `rewind` record is committed while no resync is pending, the committed-update subscription stays healthy, and queuing its update does not exceed the 16 MiB droppable limit
- **THEN** the client receives its `update`, then `resync` and a `snapshot` of the rewound tree; the client does not apply the rewind to its tree, and after the replacement snapshot its mirror equals that snapshot's tree

#### Scenario: Rewind crosses the droppable limit
- **WHEN** an output flush is held, no resync is pending, the committed-update subscription stays healthy, and a rewind commits between exchanges whose encoded update takes queued droppable output above 16 MiB
- **THEN** the rewind update is discarded with the queued droppable events, exactly one resync is pending, and releasing the flush delivers one `resync` followed by a replacement `snapshot` whose tree equals the journal folded through its captured offset and reflects the rewind

#### Scenario: Rewind while a resync is pending
- **WHEN** a stalled output flush leaves one resync pending after droppable overflow, a rewind commits between exchanges before the marker is consumed, and the output flush is released
- **THEN** the rewind needs no separate `update`, exactly one `resync` and replacement `snapshot` are delivered for the pending recovery, and the snapshot reflects the rewind and every surviving change through its captured offset

#### Scenario: Offsets after resume
- **WHEN** a resumed session's torn tail was cut on open, and opening the session appends no record after the cut
- **THEN** the snapshot's offset is the cut journal's length, which is the committed journal length at snapshot capture, and the client takes no earlier offset as valid

#### Scenario: Torn tail followed by request recovery
- **WHEN** a resumed journal contains an admitted submit request `q7` followed by a torn tail, truncation leaves length L, and opening the session appends the interrupted-request settlement before the initial snapshot is captured
- **THEN** the snapshot contains `q7` in state `interrupted` with reason `effect-uncertain`, its offset equals the committed journal length after settlement and is greater than L, and the next record starting at that snapshot offset is applied exactly once

### Requirement: Resync of a slow client
The engine SHALL bound what it holds for the client. When the client reads too slowly it drops pending `update` and `stream` events, keeps at most one pending `resync` and `snapshot`, and sends them with the current offset. It never skips an update silently. While its replies are backed up, it stops reading commands.

#### Scenario: Client stops reading
- **WHEN** the client stops reading standard output, the committed-update subscription stays healthy, no rewind commits, and queued droppable output exceeds 16 MiB before the client resumes reading
- **THEN** the client receives `resync` followed by a replacement `snapshot`, and applying later updates to that snapshot gives the engine's tree

#### Scenario: Stalled reader below the droppable threshold
- **WHEN** the client stops reading standard output, 5,000 small updates accumulate, the whole droppable backlog (updates, model streams, reserved status projections and bytes awaiting flush) stays at or below 16 MiB, the committed-update subscription stays healthy, no rewind commits, and the client resumes reading
- **THEN** the client receives every update in order without `resync`, and applying those updates gives the engine's tree

#### Scenario: Mixed droppable backlog crosses the limit
- **WHEN** an output flush is held, no rewind commits, the committed-update subscription stays healthy, and queued updates and streams together exceed 16 MiB although neither category exceeds 16 MiB alone
- **THEN** the engine discards the queued droppable events, leaves exactly one resync pending, and releasing the flush delivers a resync followed by a replacement snapshot covering the committed updates through its captured offset

#### Scenario: Repeated overflow while stalled
- **WHEN** the output flush is held, queued droppable output exceeds 16 MiB, and the engine produces two further batches of updates that would each exceed 16 MiB if queued, while the committed-update subscription stays healthy
- **THEN** exactly one resync is pending, neither later batch accumulates in the droppable queue, and releasing the flush delivers one `resync` followed by one replacement `snapshot` whose tree equals the journal folded through its captured offset; applying later updates gives the engine's tree

#### Scenario: Commands while output is stalled
- **WHEN** the client stops reading and keeps writing `status` commands
- **THEN** the engine stops reading input when pending reliable replies exceed 1 MiB, and the client's writes block instead of the engine's memory growing; exactly 1 MiB does not pause command reading

#### Scenario: Client keeps up
- **WHEN** the client reads promptly, queued droppable output never exceeds 16 MiB, no rewind commits, and the committed-update subscription does not request resynchronization
- **THEN** the engine sends no `resync`

#### Scenario: Droppable overflow despite a prompt reader
- **WHEN** the client reads promptly, no rewind commits, the committed-update subscription stays healthy, and one encoded `stream` event exceeds 16 MiB
- **THEN** the oversized event is discarded, the client receives `resync` followed by a replacement `snapshot`, and applying later updates gives the engine's tree

#### Scenario: Prompt reader during rewind
- **WHEN** a client reads promptly, no resync is pending, the committed-update subscription stays healthy, and a rewind commits between exchanges without its update taking queued droppable output above 16 MiB
- **THEN** the client receives the rewind `update`, followed by `resync` and a replacement `snapshot` of the rewound tree

#### Scenario: Second rewind before the first resync is consumed
- **WHEN** an earlier output flush is held, a rewind from turn 8 to turn 6 queues its update and resync marker, a second rewind to turn 4 commits before that marker is consumed, neither output threshold is crossed, and the committed-update subscription stays healthy
- **THEN** releasing the flush delivers the first rewind's update, no separate update for the second rewind, and exactly one resync followed by a replacement snapshot whose tree equals the journal folded through its captured offset and whose current turn is 4

### Requirement: Interrupt, answer and status
`interrupt` SHALL cancel the running exchange and reply with whether one was running. An interrupt that arrives before the exchange's end record is queued makes the exchange `cancelled` and completes its submit request with `state: completed` and `outcome.state: cancelled`; one that arrives while the end record or the request completion flushes is accepted, replies `running: true`, and leaves the recorded outcome unchanged. `answer` replies to an open `prompt` by its key; a refused answer returns the refusal and the prompt stays open. `status` reports a request id as `not-admitted`, `admitted`, `completed`, `failed` or `interrupted`, with any recorded outcome or reason. A request that is `admitted` or `interrupted` is never executed again by the engine.

#### Scenario: Status after a crash
- **WHEN** an engine died mid-exchange for request `r9`, and a new engine on the resumed session gets `status` for `r9`
- **THEN** the reply is `interrupted` with reason `effect-uncertain`, and `r9` is not executed again

#### Scenario: Unknown request
- **WHEN** `status` names an id that was never submitted
- **THEN** the reply is `not-admitted`

#### Scenario: Wrong answer
- **WHEN** `answer` replies `c` to a question offering `a` and `b`
- **THEN** the reply is `error` with `answer must be one of: a, b`, and the `prompt` stays open

#### Scenario: Interrupt during the end record's flush
- **WHEN** the end record `done` is queued, its flush is held, and `interrupt` arrives
- **THEN** the interrupt reply says `running: true`, and a `status` read before releasing the flush reports `admitted`
- **WHEN** the end-record flush is released and the subsequent request completion commits
- **THEN** `status` reports the request `completed` with outcome state `done`

#### Scenario: Interrupt during the request completion's flush
- **WHEN** the exchange-end record `done` is committed, the request-completion flush is held, and `interrupt` arrives
- **THEN** the interrupt reply says `running: true`, and a `status` read before releasing the flush reports `admitted`
- **WHEN** the flush is released and the completion commits
- **THEN** `status` reports the request `completed` with outcome state `done`

#### Scenario: Status after an interrupt before the end record
- **WHEN** an admitted exchange for request `r9` is interrupted before its end record is queued, its request completion commits, and the client asks for `status` of `r9`
- **THEN** the exchange is `cancelled`, the status reply has `state: completed` and `outcome.state: cancelled`, and the engine does not execute `r9` again
