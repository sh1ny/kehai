## MODIFIED Requirements

### Requirement: Exchanges and steps
A user prompt SHALL start one exchange. An exchange runs steps: each step is one model request and is one journal turn. A step that ends with tool calls runs them, then starts the next step unless the exchange stops for its own reason (cancellation, failure, the step limit or a native-compaction stop), in which case queued steers are dropped. A step that completes without tool calls while a steer is queued for the exchange also starts the next step, unless the exchange stops for its own reason, or the steered request fails a local guard, in which case the steers are dropped and the exchange ends `done` unless the interrupt came before its end record was queued. The exchange ends `done` when a step completes without tool calls and no steer is queued, `cancelled` when an interrupt arrives before its end record is queued, or `stopped` or `failed` with a recorded reason. An interrupt accepted after the end record is queued, while it or the request completion flushes, does not change the recorded outcome. At most one exchange runs at a time.

#### Scenario: Interrupt after the end record is queued
- **WHEN** the exchange's `done` end record is queued and its flush is held when an interrupt arrives, then the flush is released and the subsequent request completion commits
- **THEN** the exchange is `done` and its request is `completed` with outcome state `done`

#### Scenario: Prompt answered after one tool round
- **WHEN** the user submits `list lib`, the model's first step calls `ls` and its second step answers in text
- **THEN** the exchange records two steps on consecutive journal turns, the `ls` call is settled, and the exchange ends `done`

#### Scenario: Prompt while an exchange runs
- **WHEN** a valid second `submit` with a new request id arrives while an exchange is running
- **THEN** it is refused with `busy`, nothing is recorded for it, and the running exchange continues

#### Scenario: Duplicate submit while its exchange runs
- **WHEN** `submit` request `r1` is admitted, its exchange is running, and the client repeats `r1` with the same fingerprint
- **THEN** the reply reports its recorded state `admitted`, not `busy`, no second admission is recorded, and no second exchange starts

#### Scenario: Steer queued when the model answers
- **WHEN** a step completes with text and no calls, with no stop of its own, while steer `s1` is queued for the exchange, and the request with `s1` passes every guard
- **THEN** the exchange does not end; its next step lists `s1`

#### Scenario: Steer queued at a native-compaction stop
- **WHEN** a step past the compaction threshold completes with no calls and no compaction item while steer `s1` is queued
- **THEN** no further step is created, the exchange ends `stopped`, and `s1` is recorded `failed` with `dropped: stopped`

#### Scenario: Tool round at the step limit
- **WHEN** the last step the step limit allows ends with an `ls` call that succeeds, no native-compaction stop applies to it, and steer `s1` is queued
- **THEN** the call settles, no further step or provider request is made, the exchange ends `stopped` with the step-limit reason, and `s1` is recorded `failed` with `dropped: step limit`, never delivered

#### Scenario: Tool round at a native-compaction stop
- **WHEN** a native step whose reported input usage is past the compaction threshold has no compaction item and ends with an `ls` call that succeeds, while steer `s1` is queued
- **THEN** the call settles, no further step or provider request is made, the exchange ends `stopped` with the native-compaction reason, and `s1` is recorded `failed` with `dropped: stopped`, never delivered

#### Scenario: Native-compaction stop on the last allowed step
- **WHEN** the last step the step limit allows is native, reports input usage past the compaction threshold, has no compaction item, and ends with an `ls` call that succeeds, while admitted steer `s1` is queued and no interrupt arrives
- **THEN** the call settles, no further step or provider request is made, the exchange ends `stopped` with the native-compaction reason, not the step-limit reason, and `s1` is recorded `failed` with `dropped: stopped`

#### Scenario: Calibration step with a new boundary and a tool call
- **WHEN** a native calibration step's response holds a valid new compaction item, reports no usage, and ends with an `ls` call that succeeds, while admitted steer `s1` is queued, no other mandatory stop applies, and the follow-up request with `s1` passes every guard
- **THEN** no native-compaction stop is recorded, the exchange continues, and its next step is built from the new boundary and lists `s1`

### Requirement: Requests rebuilt from the tree
Requests SHALL rebuild from the tree: instructions (fixed built-in text, child role instructions if any, then captured workspace context), ordered conversation and each stored call result's centrally composed output. Compaction items SHALL remain unchanged. Reasoning items SHALL remain unchanged, except that, with no compaction boundary selected, an item of a step recorded under another provider, route or model than the request's SHALL be left out, whatever else in its lineage differs; with a boundary, the compaction rules apply. Calls without terminal states SHALL NOT be sent. A step's steers SHALL be sent as user input whatever the step's final state, unless the step is at or before the selected compaction boundary. Conversation SHALL use the latest committed compaction item and its suffix after boundary/suffix-lineage validation, or full history without a boundary.

#### Scenario: Tool output is the composed envelope
- **WHEN** a `bash` call produced 50,000 lines and the next step is built
- **THEN** that call's output in the request is exactly the composer's envelope for its stored result, with the truncation line and handle, and no other text

#### Scenario: Resumed session
- **WHEN** a session whose last exchange was interrupted is reopened and the user submits a new prompt
- **THEN** the request holds every surviving projected item and the composed output of every finalized call, including those finalized as `cancelled`

#### Scenario: Instructions from the exchange's context
- **WHEN** a step of exchange 2 is built after `AGENTS.md` changed on disk during that exchange
- **THEN** its instructions hold the `AGENTS.md` text captured when exchange 2 started, not the current file

#### Scenario: Session from before this change
- **WHEN** a session whose exchanges record no context key is resumed, it has no compaction boundary, every earlier reasoning item belongs to the request's provider, route and model, and its next request is built
- **THEN** a context is captured for the new exchange, and the earlier projected items are sent unchanged

#### Scenario: Legacy session resumed under another model
- **WHEN** a session whose exchanges record no context key has no compaction boundary, a completed step contains a message and a reasoning item recorded under `gpt-6.1-sol`, and the session is resumed under `gpt-6.3-astra` on the same provider and route
- **THEN** the new exchange captures its context, and its request contains the earlier message unchanged but omits that reasoning item

#### Scenario: Boundary in a tool step
- **WHEN** a completed response contains calls on both sides of a compaction item
- **THEN** every call executes at most once, the next input has no orphan call/output pairs, post-boundary pairs are retained, and terminal outputs from pre-boundary calls are sent once as explicit recovery notes keyed by call id rather than orphan function outputs

#### Scenario: Incompatible boundary
- **WHEN** a surviving boundary belongs to a different provider, route, model or captured instruction/tool identity
- **THEN** no request is sent and the user receives an incompatible-continuity stop with rewind/new-session guidance

#### Scenario: Reasoning from another model, no boundary
- **WHEN** a session with no compaction boundary has reasoning items recorded under `gpt-6.1-sol`, and the next request is built for `gpt-6.3-astra` on the same provider and route
- **THEN** those reasoning items are left out, and the steps' messages, calls and outputs are sent

#### Scenario: Reasoning from another model after an instruction change
- **WHEN** a session with no compaction boundary has reasoning items of a step recorded under `gpt-6.1-sol` with instruction digest `a1`, the instructions now have digest `b2`, and the request is built for `gpt-6.3-astra` on the same provider and route
- **THEN** those reasoning items are left out, and the request is sent

#### Scenario: Steer on a cancelled step
- **WHEN** step 14 lists steer `use the fake clock` and was recorded `cancelled`, and the next exchange's request is built selecting no compaction boundary or one strictly before step 14
- **THEN** the request holds `use the fake clock` as a user message at step 14's place, and none of step 14's partial output

### Requirement: Interrupt
An interrupt SHALL cancel the running exchange: it aborts the provider stream and cancels every pending or running call of the exchange, then records the exchange `cancelled`, when it arrives before the exchange's end record is queued. An interrupt that arrives while the end record or the request completion flushes is accepted and leaves the recorded outcome unchanged. Text streamed before the interrupt is kept on the step as partial text and is not sent to the model. Jobs already in the background are untouched.

#### Scenario: Interrupt during a model stream
- **WHEN** the user interrupts while the model is streaming text
- **THEN** the step is recorded `cancelled` with the partial text, no tool call of that step runs, and the exchange ends `cancelled`

#### Scenario: Interrupt while tools run
- **WHEN** the user interrupts while a foreground `bash` call and a permission prompt are open
- **THEN** both calls are recorded `cancelled` with reason `user`, the prompt is withdrawn, and no further step starts

#### Scenario: Interrupt while the step commits
- **WHEN** the user interrupts after a step's stream completed with two `write` calls, while the step's completion record is still being written
- **THEN** both calls are recorded `cancelled` with reason `user` and a stored result, neither file is written, and the exchange ends `cancelled`

#### Scenario: Interrupt when idle
- **WHEN** an interrupt arrives while no exchange runs
- **THEN** nothing is recorded and the reply says no exchange was running

#### Scenario: Interrupt while the end record flushes
- **WHEN** the exchange's `done` end record is queued, its flush is held, and an interrupt arrives
- **THEN** the interrupt reply says an exchange was running, the committed exchange is still `running`, and its request is still `admitted`
- **WHEN** the end-record flush is released and the subsequent request completion commits
- **THEN** the exchange is `done` and its request is `completed` with outcome state `done`

### Requirement: Step limit
An exchange SHALL run at most 200 steps. When the 200th step ends with tool calls, the calls run, and the exchange ends `stopped` with reason `step limit (200)` instead of starting another step, unless an earlier mandatory stop ended that step, such as a native-compaction stop, whose reason is recorded instead. No 201st step is created and no provider request for a 201st step is sent. Permitted retries of an existing step count as attempts of that step, not additional steps.

#### Scenario: Runaway loop
- **WHEN** a model keeps calling tools on every step, and no earlier mandatory stop ends the 200th step
- **THEN** after the 200th step's calls settle the exchange ends `stopped` with `step limit (200)`, and no provider request for a 201st step is sent

#### Scenario: Normal exchange
- **WHEN** an exchange finishes in 3 steps
- **THEN** no step limit is recorded

#### Scenario: Native-compaction stop on the 200th step
- **WHEN** the 200th step is native, reports input usage past the compaction threshold, has no compaction item, and ends with an `ls` call that succeeds, while admitted steer `s1` is queued and no interrupt arrives
- **THEN** the call settles, the exchange ends `stopped` with the native-compaction reason, not `step limit (200)`, `s1` is recorded `failed` with `dropped: stopped`, and no provider request for a 201st step is sent

#### Scenario: Retry on the last allowed step
- **WHEN** the first 199 steps each complete in one attempt with tool calls, the first attempt of step 200 receives `rate_limited` with `Retry-After: 3`, the injected clock passes the wait, the permitted retry completes with an `ls` call that succeeds, and no earlier mandatory stop applies
- **THEN** step 200 records two attempts, the exchange has exactly 200 steps and 201 provider attempts, the call settles once, the exchange ends `stopped` with `step limit (200)`, and no provider request for another step is sent
