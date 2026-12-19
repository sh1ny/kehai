## MODIFIED Requirements

### Requirement: Exchanges and steps
A user prompt SHALL start one exchange. An exchange runs steps: each step is one model request and is one journal turn. A step that ends with tool calls runs them, then starts the next step. A step that completes without tool calls while a steer is queued for the exchange also starts the next step. The exchange ends `done` when a step completes without tool calls and no steer is queued, `cancelled` on interrupt, or `stopped` or `failed` with a recorded reason. At most one exchange runs at a time.

#### Scenario: Prompt answered after one tool round
- **WHEN** the user submits `list lib`, the model's first step calls `ls` and its second step answers in text
- **THEN** the exchange records two steps on consecutive journal turns, the `ls` call is settled, and the exchange ends `done`

#### Scenario: Prompt while an exchange runs
- **WHEN** a second prompt is submitted while an exchange is running
- **THEN** it is refused with `busy`, nothing is recorded for it, and the running exchange continues

#### Scenario: Steer queued when the model answers
- **WHEN** a step completes with text and no calls while steer `s1` is queued for the exchange
- **THEN** the exchange does not end; its next step lists `s1`

### Requirement: Requests rebuilt from the tree
Requests SHALL rebuild from the tree: instructions (fixed built-in text, child role instructions if any, then captured workspace context), ordered conversation and each stored call result's centrally composed output. Compaction items SHALL remain unchanged. Reasoning items SHALL remain unchanged, except that, with no compaction boundary selected, an item of a step recorded under another provider, route or model than the request's SHALL be left out, whatever else in its lineage differs; with a boundary, the compaction rules apply. Calls without terminal states SHALL NOT be sent. A step's steers SHALL be sent as user input whatever the step's final state. Conversation SHALL use the latest committed compaction item and its suffix after boundary/suffix-lineage validation, or full history without a boundary.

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
- **WHEN** a session whose exchanges record no context key is resumed and its next request is built
- **THEN** a context is captured for the new exchange, and the earlier items are sent unchanged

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
- **WHEN** step 14 lists steer `use the fake clock` and was recorded `cancelled`, and the next exchange's request is built
- **THEN** the request holds `use the fake clock` as a user message at step 14's place, and none of step 14's partial output