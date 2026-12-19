# Spec Delta

## Purpose

Lets a user add input to a running exchange without interrupting it. A steering message is admitted durably, attached to the next step of the exchange as user input, and never lost silently when the exchange ends first or the engine dies.

## ADDED Requirements

### Requirement: Steer admission
A `steer {id, text, exchange, request}` with a new id SHALL be admitted only while the named exchange is the running one and its node's `request` field holds `request`; steering an idle engine or a different exchange, or a 17th queued or reserved steer for one exchange, SHALL be refused without recording anything.

#### Scenario: Same id, other submit
- **WHEN** `s1` was recorded for `x-00000012` and request `r1`, and `s1` arrives again with the same text and exchange but request `r2`
- **THEN** the reply is the collision error, and nothing is recorded

#### Scenario: Delayed steer after the key was reused
- **WHEN** `r1` ran as `x-00000012`, the session was rewound, `r2` now runs as a new `x-00000012`, and `steer {id: s1, exchange: x-00000012, request: r1}` arrives with a new id
- **THEN** it is refused as a stale exchange, nothing is recorded, and `r2`'s exchange receives no steer

#### Scenario: Idle engine
- **WHEN** no exchange is running and the client sends a valid `steer` with a new id
- **THEN** the reply is `error` with `idle: no exchange is running`, and nothing is recorded

#### Scenario: Stale exchange
- **WHEN** the client sends a valid `steer` with a new id naming `x-00000012` while `x-00000015` is running
- **THEN** the reply is `error` with `stale: x-00000015 is running`, and nothing is recorded

#### Scenario: Too many queued steers
- **WHEN** 16 steers are queued for the running exchange and a valid 17th steer with a new id arrives for that exchange
- **THEN** the reply is `error` with `too many queued steers`, and nothing is recorded for it

### Requirement: Known steer ids answered first
A `steer` SHALL first look its id up, as `submit` does: a known id SHALL be answered with its recorded state, or the collision error when the fingerprint differs, before any other check. The fingerprint covers the type `steer`, the id, the exchange key, the starting submit's request id and the text.

#### Scenario: Duplicate steer
- **WHEN** a valid `steer` with id `s1` is admitted and the client sends it again with the same fingerprint
- **THEN** one request record exists, the second reply reports its recorded state, and `s1` is listed by at most one step

#### Scenario: Duplicate after the exchange ended
- **WHEN** `s1` was delivered by `s-00000014`, exchange `x-00000012` has ended, no exchange runs, and the client sends `steer` `s1` again with the same fingerprint
- **THEN** the reply reports `completed` with step `s-00000014`, not `idle`

#### Scenario: Duplicate while the queue is full
- **WHEN** 16 steers including `s3` are queued for the running exchange and the client sends `steer` `s3` again
- **THEN** the reply reports `s3`'s state `admitted`, not `too many queued steers`

#### Scenario: Collision while idle
- **WHEN** no exchange runs and the client sends `steer` `r1`, where `r1` is a recorded `submit`
- **THEN** the reply is the collision error, not `idle`

### Requirement: Steer request record
The engine SHALL check the exchange, take the next order number and add a reserved entry to the exchange's queue in one indivisible step, then write one `meta/requests/<id>` record, before the reply, holding kind `steer`, exchange, request, text, order number (from 1, gaps allowed) and state `admitted`, or state `failed` with `dropped: stale exchange` when the exchange is not running at the record's queue head. An `admitted` record is the queued steer.

#### Scenario: Admitted steer
- **WHEN** exchange `x-00000012` is running, no steer has yet been reserved for it, and the client sends a valid `steer` with new id `s1` and text `use the fake clock` for it
- **THEN** the reply is `admitted`, and `meta/requests/s1` holds state `admitted`, kind `steer`, exchange `x-00000012`, the text and order 1, written as one journal record

#### Scenario: Order continues after attachment
- **WHEN** the first reservation of a running exchange was admitted with order 1 and attached to a step, no other reservation has been made, and a valid steer with new id `s2` arrives for that exchange
- **THEN** `s2` is admitted with order 2, although the queue was empty when it arrived

### Requirement: Steer reservation outcomes
A reserved entry SHALL become eligible for a step only when its own admission record was appended with state `admitted`; one appended as a stale drop SHALL be removed and its reply SHALL be that failed state. When the admission finds an existing request with that id or a collision, only that entry SHALL be removed, never another with the same id; it causes no additional attachment, a collision never attaches its text, the reply reports the recorded state or collision, and the exchange goes on.

#### Scenario: Collision on a reserved steer
- **WHEN** two steers with id `s1`, the same running exchange and starting submit request, but different texts pass the initial lookup before either admission commits, both are reserved, and the first admission commits before the second reaches the writer queue head
- **THEN** the first admission remains eligible, the second replies with the collision error and its reservation is removed, exactly one admission record exists for `s1`, and the second text is never attached; after the first steer is delivered, the second reservation does not prevent the exchange from ending

#### Scenario: Duplicate of a delivered steer
- **WHEN** `s1` is listed by `s-00000014` and the client sends `steer` `s1` again during step 15
- **THEN** the reply reports `completed`, and the record creating `s-00000016` does not list `s1`

#### Scenario: Identical duplicate on a reserved steer
- **WHEN** two identical steers with id `s8` pass the initial lookup and reserve before either admission commits, the first admission commits, the second finds that admission at its writer queue head, step 20 finishes with no calls, no mandatory stop applies, and the candidate containing the first steer passes every guard
- **THEN** exactly one admission record exists, the second reply reports `admitted`, only the second reservation is removed as a duplicate, step 21 lists `s8` and its text exactly once, and no later step lists `s8`

### Requirement: Steer admission write failure
When the admission append or its flush fails, the writer SHALL become broken as for any failed append, the engine SHALL stop on the storage error, and the entry SHALL never be listed. A writer already closed or broken SHALL refuse the admission, and the entry SHALL be removed.

#### Scenario: Admission write fails while the next step is created
- **WHEN** steer `s2` is reserved for `x-00000012` while step 13 ends with calls, and writing its admission record fails
- **THEN** the record creating `s-00000014` is not appended, the writer is broken, and the engine stops with the storage error

#### Scenario: Admission flush fails after the line reached the disk
- **WHEN** the admission record of `s2` was written in full but its flush reported a failure, the engine stopped, and the session is opened again
- **THEN** recovery records `s2` `failed` with `dropped: interrupted`, and no step lists it

#### Scenario: Admission write fails before the line reached the disk
- **WHEN** the admission record of `s2` did not reach the disk, the engine stopped, and the session is opened again
- **THEN** `meta/requests/s2` does not exist

### Requirement: Steer attachment to a step
Before each step of an exchange other than its first, the engine SHALL wait until no entry of that exchange is reserved, then list the steers admitted at its candidate's capture, in order number, when that candidate passes as `steers: [{request, text}]` in the single journal record that creates `body/steps/<step>`. That record is the commit point: a steer is delivered exactly when a step record lists it. Each listed request SHALL then be completed with outcome `{step}`.

#### Scenario: Delivery after tool calls
- **WHEN** a steer is admitted while step `s-00000013` runs `dart test`, that step then completes with the call, and the candidate for `s-00000014` passes every guard
- **THEN** the record creating `s-00000014` lists `s1` and its text, and `meta/requests/s1` is then `completed` with outcome step `s-00000014`

#### Scenario: Two steers
- **WHEN** steers `s1` then `s2` are queued before the same boundary, and the candidate with both passes every guard
- **THEN** both are listed on the same step record, `s1` first

#### Scenario: Steer arriving during the step
- **WHEN** steer `s2` is admitted after the record creating `s-00000014` was committed
- **THEN** `s2` is not attached to `s-00000014` and waits for the next step

### Requirement: Steers never cancel running work
A steer SHALL NOT cancel a running model stream or tool call.

#### Scenario: Steer during a tool call
- **WHEN** steer `s1` is admitted while step 13 runs `dart test`, which takes 40 s
- **THEN** `dart test` runs to its end whatever happens to `s1`, and when the candidate for step 14 passes every guard, step 14 lists `s1`

### Requirement: Steers in requests
A step's steers SHALL be user input to that step. Every request built for a step, and every later request rebuilt from the tree whose selected history includes the step (not at or before a selected compaction boundary), SHALL place the step's steers as user messages, in list order, after the previous step's call outputs and before the step's own model output. The generated sensorium item SHALL stay the last item of each request.

#### Scenario: Request for the steered step
- **WHEN** the request for `s-00000014` is built with `s1` attached
- **THEN** its items end with step 13's call output, the user message `use the fake clock`, then the sensorium item

#### Scenario: Rebuilt after completion
- **WHEN** a later exchange's request is built from a tree where `s-00000014` lists `s1` and completed with output, step 13's call output survives projection, and the request selects no compaction boundary or one strictly before step 14
- **THEN** `use the fake clock` appears once, after step 13's call output and before step 14's output

### Requirement: Steers in rebuilt history
Steers SHALL be projected for every step that lists them, whatever the step's final state. Steers of steps before a selected native compaction boundary, and of the boundary step itself, SHALL be left out with the rest of the compacted history.

#### Scenario: Steered step failed
- **WHEN** `s-00000014` lists `s1` and ends `failed`, and a later request is built selecting no compaction boundary or one strictly before step 14
- **THEN** the user message `use the fake clock` is still in the request, at the same position, and step 14's output is not

#### Scenario: Compaction boundary after the steer
- **WHEN** the selected compaction boundary is at `s-00000016` and `s-00000014` lists `s1`
- **THEN** no request built after the boundary contains `use the fake clock` outside the compacted item

#### Scenario: Steer on the boundary step
- **WHEN** the selected compaction boundary is at `s-00000016`, `s-00000016` lists `s2` and `s-00000017` lists `s3`
- **THEN** a request built after the boundary has no `s2` outside the compacted item and contains `s3` exactly once, before step 17's output

### Requirement: Steers of an exchange that lost ownership
When the guarded record creating a step is refused because the exchange is no longer running, the writer SHALL stay usable, every steer the record listed and every other admitted steer of that exchange SHALL be recorded `failed` with reason `dropped: stale exchange` in the same run, and the exchange SHALL stop without an end record.

#### Scenario: Exchange removed before the steered step
- **WHEN** steer `s1` is admitted for `x-00000012`, and before the record creating `s-00000014` is appended the exchange is no longer `running`
- **THEN** that record is refused, `s1` is recorded `failed` with `dropped: stale exchange`, the writer accepts later records, and no step lists `s1`

### Requirement: Steer settlement behind the step record
The step record and the completion of each request it lists SHALL be appended by one writer queue entry, holding one write-gate permit, with no other writer operation between them. At its queue head the entry SHALL read the exchange's cancel token: when it has fired, nothing is attached and the steers are recorded `failed` with `dropped: cancelled`; after the check passes, a cancel no longer prevents the append.

#### Scenario: Interrupt while the attachment waits
- **WHEN** the candidate with `s1` passed, `attachSteers` waits for a write-gate permit, and the user interrupts
- **THEN** at its queue head the entry sees the cancel, appends no step, records `s1` `failed` with `dropped: cancelled`, the exchange ends `cancelled`, and later requests do not carry `s1`; the client that sent `s1` puts its text back in the draft once and keeps it out of Alt+U, and a later client start lists it under Alt+U if not dismissed

#### Scenario: Interrupt during the held flush
- **WHEN** a non-calibration candidate carrying `s1` passes the queue-head check, the user interrupts while the step record's flush is held, all writes succeed, and the next exchange passes its request guards with no selected compaction boundary at or after that step
- **THEN** the step and `s1`'s completion are appended, `s1` is delivered on a cancelled step, and the next exchange's provider request carries it as user input

#### Scenario: Interrupt during a calibration attachment
- **WHEN** a calibration candidate carrying `s1` passes the queue-head check, the user interrupts while the step record's flush is held, all writes succeed, and the next exchange uses the same lineage and boundary under `provider_native`, has no compatible usage or newer boundary, and passes every check that precedes the calibration-consumption check, the serialized-body limit included
- **THEN** `s1` is completed as delivered on the cancelled step, the calibration allowance remains consumed, the next exchange stops with the native-compaction reason for a consumed calibration allowance (`calibration allowance consumed`), no provider request is sent for that exchange, and `s1` is not requeued

#### Scenario: Write gate saturated
- **WHEN** all 48 write-gate permits are held, `attachSteers` for a step listing 16 steers is enqueued, then two other gated writes are enqueued, and one permit is released
- **THEN** the released permit is handed to `attachSteers`, and the step record and its 16 completions are appended consecutively, with neither other write between them

#### Scenario: Failure after the step record
- **WHEN** the step record listing `s1` and `s2` commits, `s1`'s completion commits, and the append of `s2`'s completion fails
- **THEN** the writer is broken and the engine stops, and on reopen `s2` is recorded `completed` with that step from the step record

#### Scenario: Reopen after each record
- **WHEN** the journal of that operation is cut after the step record, after the first completion and after the last
- **THEN** every reopen ends with both steers `completed` with that step

### Requirement: Calibration attachment is durable in its step record
When a calibration candidate carrying steers passes its queue-head check, its creating step record SHALL carry the request lineage, the selected boundary and top-level `calibration: true` together with the steers, so that this record alone establishes both the steers' delivery and the boundary's calibration consumption. Consumption SHALL NOT depend on a later cancellable merge.

#### Scenario: Reopen after a calibration attachment before steer completion
- **WHEN** a guarded calibration candidate carrying `s1` commits its creating step record, the engine dies before appending `s1`'s completion, and the session is reopened, and the next exchange uses the same lineage and boundary under `provider_native`, has no compatible usage or newer boundary, and passes every check that precedes the calibration-consumption check, the serialized-body limit included
- **THEN** recovery completes `s1` as delivered on that step, the calibration allowance remains consumed, and the next exchange stops with `calibration allowance consumed` without submitting a provider request

### Requirement: Submit outcome after a stale attachment
When an attachment is refused because the exchange is no longer running, the driver SHALL complete the exchange's submit request (`state: completed`) with outcome `{exchange, state: cancelled, reason: stale exchange}` and clear its busy flag, so the engine accepts the next `submit` without a restart.

#### Scenario: Stale attachment, then a resync
- **WHEN** the attachment for `x-00000012`, started by `r1`, is refused as stale, the client has `then lint` queued, and a resync follows
- **THEN** `meta/requests/r1` has `state: completed`, `outcome.exchange: x-00000012`, `outcome.state: cancelled` and `outcome.reason: stale exchange`; the client returns `then lint` to the draft, and a new `submit` is admitted

### Requirement: Rewind only while idle
Every `rewind` record, whichever writer method submits it, SHALL be refused at the writer's queue head with `cannot rewind while a turn runs` while any exchange is `running`, a grant reservation is held, or the driver is busy from a `submit`'s checks until its exchange ends.

#### Scenario: Rewind queued ahead of a submit's admission
- **WHEN** a rewind is queued, and before it reaches the queue head a `submit` passes its turn and selection checks
- **THEN** the rewind is refused, and the `submit` is admitted against the history it checked

#### Scenario: Rewind queued behind a submit's admission
- **WHEN** a `submit`'s admission record has committed and a rewind reaches the queue head before the exchange node is created
- **THEN** the rewind is refused, and the exchange is created

#### Scenario: Rewind through a generic append
- **WHEN** a `rewind` record is passed to `apply` while exchange `x-00000012` is running
- **THEN** it is refused with `cannot rewind while a turn runs`, nothing is appended, and the grant generation is unchanged

#### Scenario: Rewind during a turn
- **WHEN** a rewind is requested while exchange `x-00000012` is running with steer `s1` admitted
- **THEN** the rewind is refused, nothing is appended for it, and `s1` is later delivered or dropped as usual

#### Scenario: Rewind queued behind a steered step
- **WHEN** a rewind is enqueued while the operation creating `s-00000014` (listing `s1`) holds the writer, and the exchange is still running when the rewind reaches the queue head
- **THEN** the rewind is refused, and `s1` is completed with outcome step `s-00000014`

### Requirement: A rewind leaves nothing running
In the same writer queue entry as a committed `rewind` record, after it, the writer SHALL append a `merge` of `{state: cancelled, reason: rewound}` for every step and exchange the rewind restored as `running`, and only those, with `last` for an exchange. Restored terminal steps and calls SHALL stay unchanged. Nothing SHALL be re-run.

#### Scenario: Rewind between two steps of an exchange
- **WHEN** exchange `x-00000012` ran step `s-00000012` with calls at turn 12 and ended `done` at turn 13, no surviving compaction boundary cuts step 12, and the idle session is rewound to turn 12
- **THEN** the journal holds the `rewind` record followed by one merge setting `x-00000012` to `cancelled` with reason `rewound`; `s-00000012` stays `completed` with its calls and outputs; no node is `running`; and the next request holds step 12's response, calls and call outputs

#### Scenario: Rewind restores a step cut by compaction
- **WHEN** step `s-00000030` completed with call `c1` and its output at turn 30, a compaction boundary that survives the rewind falls in step 30 after `c1`, and the idle session is rewound to turn 30
- **THEN** `s-00000030` and `c1` stay unchanged in the tree, and the next request does not hold `c1` as a call item; its result appears only as the tool-result note the request builder writes for calls before the cut

#### Scenario: Restored running step
- **WHEN** a journal built for the test holds step `s-00000020` still `running` at the end of turn 20 inside exchange `x-00000020`, and the idle session is rewound to turn 20
- **THEN** both `s-00000020` and `x-00000020` are set to `cancelled` with reason `rewound`, and other steps are unchanged

#### Scenario: Second rewind and a submit afterwards
- **WHEN** after that rewind the session is rewound again to turn 11, and then a `submit` arrives
- **THEN** the second rewind is accepted, and the `submit` is admitted as a new exchange, the only one `running`

#### Scenario: Failure after the rewind record
- **WHEN** the `rewind` record commits and the append of the first settling merge fails
- **THEN** the writer is broken and the engine stops, and the next open records the restored exchange `cancelled` with reason `interrupted` before accepting commands, leaving `s-00000012` `completed`

### Requirement: Admission checks the exchange
A steer's admission SHALL check at its queue head that its exchange is `running` and its node's `request` is the steer's `request`; when either fails, the admission record SHALL carry state `failed` and reason `dropped: stale exchange`, and the reply SHALL report the drop.

#### Scenario: Same key, other request at the queue head
- **WHEN** steer `s5` for `x-00000012` and request `r1` reaches its queue head while `x-00000012` runs for request `r2`
- **THEN** `s5` is recorded `failed` with `dropped: stale exchange`, and `r2`'s exchange gets no steer

#### Scenario: Admission queued behind a refused attachment
- **WHEN** steer `s3` is reserved while the operation attaching `s1` to `x-00000012` is queued, and that operation finds the exchange no longer running
- **THEN** `s1` is recorded `failed` with `dropped: stale exchange`, `s3`'s admission record carries `failed` with the same reason, and the reply to `s3` reports the drop

#### Scenario: Admission waiting for write-gate credit
- **WHEN** steer `s4`'s admission waits for a write-gate permit while the attachment for `x-00000012` is refused as stale
- **THEN** when `s4` reaches the queue head its record carries `failed` with `dropped: stale exchange`, and no steer of `x-00000012` is `admitted`

### Requirement: Steers attached only when the request fits
Before writing a step record with steers, the engine SHALL build its request from one snapshot with the steers admitted at capture, in order, and run every applicable guard and the body check. If all pass, the candidate is eligible for guarded attachment, and a provider request sent for that step SHALL be that request, never a rebuild. If any refuses, it SHALL attach no steer, record each `failed` with `dropped: request too large (<guard>)`, and decide as if none were queued.

#### Scenario: Body limit
- **WHEN** under the `off` strategy, with 700 KiB of history, steer `s1` of 400 KiB is admitted and the step completes with no calls, no mandatory stop or interruption applies, the serialized candidate exceeds 1 MiB, and every other applicable guard passes, the configured-window check included
- **THEN** no step is created, no provider request is sent, `s1` is recorded `failed` with `dropped: request too large (serialized request exceeds 1 MiB)`, and the exchange ends `done`

#### Scenario: Steer admitted during a passing build
- **WHEN** the candidate for step 21 holds `s1`, perception collection is suspended, `s2` is admitted, and the build then passes every guard
- **THEN** step 21 lists only `s1`, and `s2` stays queued for step 22

#### Scenario: Steer admitted during a failing build
- **WHEN** step 20 had no calls, the candidate holds `s1`, perception collection is suspended, `s2` is admitted, and the build fails the body check
- **THEN** `s1` is dropped with `request too large`, `s2` with `exchange ended`, one candidate was built, no step is created, and the exchange ends `done`

#### Scenario: Steer admitted during a failing build before a follow-up
- **WHEN** step 20 ended with calls, the candidate holds `s1`, `s2` is admitted during the build, and the build fails a guard
- **THEN** `s1` is dropped, step 21 is built without steers, and `s2` waits for step 22

#### Scenario: Build throws
- **WHEN** the candidate with `s1` makes sensorium accounting fail to converge
- **THEN** a step record without steers is written and marked failed with the composition error, the exchange ends `stopped`, `s1` is recorded `failed` with `dropped: stopped`, no provider request is sent, and no steer stays admitted

#### Scenario: Interrupt while the build throws
- **WHEN** the candidate with `s1` is being built, `interrupt` fires the exchange's cancel token, and the build then throws `SensoriumCompositionError`
- **THEN** the exchange ends `cancelled`, not `stopped`, `s1` is recorded `failed` with `dropped: cancelled`, no provider request is sent, and the client returns its queue to the draft

#### Scenario: Build throws before a follow-up
- **WHEN** step 20 ended with calls and the candidate with `s1` throws `SensoriumCompositionError`
- **THEN** the follow-up step is written without steers and failed, the exchange ends `stopped`, and `s1` is dropped with `dropped: stopped`

#### Scenario: Native safety ceiling
- **WHEN** the preceding step completed without tool calls, no mandatory stop applies, no interruption occurs before the exchange-end decision, and under `provider_native` with threshold 100,000 tokens, outside calibration, the request estimates 110,000 tokens without steer `s1` and 130,000 with it, and its body is under 1 MiB
- **THEN** `s1` is dropped with `dropped: request too large (submission safety ceiling exceeded)`, no provider request carries it, and the exchange ends `done`

#### Scenario: Calibration cap
- **WHEN** the preceding step completed without tool calls, no mandatory stop applies, no interruption occurs before the rejection is decided, and under `provider_native` a calibration request whose boundary's calibration allowance is still available has retained content of 45,000 tokens without steer `s1` and 55,000 with it, against a threshold of 100,000, and passes every guard checked before the calibration cap, its serialized body under 1 MiB included
- **THEN** `s1` is dropped with `dropped: request too large (retained-content calibration cap exceeded)`

#### Scenario: Configured window
- **WHEN** the preceding step completed without tool calls, no mandatory stop applies, no interruption occurs before the exchange-end decision, and under the `off` strategy, so no calibration applies, usage is unknown, the configured window is 128,000 tokens, retained content is 120,000 tokens without steer `s1` and 140,000 with it, and both bodies are under 600 KiB
- **THEN** `s1` is dropped with `dropped: request too large (context overflow: unknown tokens in use; rewind or start a new session)`, no step attaches it, and no provider request is sent

#### Scenario: Next submit after a drop
- **WHEN** after the body-limit drop the user submits `short fix`
- **THEN** the request holds the history and `short fix` without `s1`, and it runs under today's guards

#### Scenario: Oversized head and a small steer
- **WHEN** steers `s1` of 150 KiB and `s2` of 20 KiB are admitted, the steered request fails the body limit, and the step had no calls
- **THEN** both are dropped with `request too large`, one build per candidate request ran (two at most), no extra step or provider request is made, and the exchange ends `done`

#### Scenario: Calls still need a follow-up
- **WHEN** a step ended with calls whose results need a follow-up, and the request with steer `s1` fails a guard
- **THEN** `s1` is dropped, and the follow-up step is built without steers by today's path

#### Scenario: Job changes between build and record
- **WHEN** a job is `pending` when the steered request's snapshot is captured, the request passes its guards, the job moves to `running` before the step record is written and stays `running` through the following snapshot, the step's calls succeed, the following step is built and submitted with no mandatory stop, and both sensorium projections retain that job's full process row without folding or omission
- **THEN** the steered step's submitted request is byte-identical to the checked one and shows the job `pending`, the step record carries the build's source offset, and the following step's request shows the job `running`
### Requirement: Cancellation wins over a steering decision
When a steered candidate's build ends, the engine SHALL read the exchange's cancel token before choosing a path; if it fired, every member and later admitted steer SHALL be dropped with `dropped: cancelled`, no follow-up step SHALL be built, and the exchange SHALL end `cancelled`. An exchange whose end record is queued after the token fired SHALL end `cancelled`.

#### Scenario: Interrupt during a failing build
- **WHEN** step 20 had no calls, one message is queued in the client, the candidate with `s1` is suspended in perception collection, the user interrupts, and the build then fails the body check
- **THEN** `s1` is recorded `failed` with `dropped: cancelled`, the exchange ends `cancelled`, no provider request is sent, and the client's queue goes to the draft unsent

#### Scenario: Interrupt during a build before a follow-up
- **WHEN** step 20 ended with calls, the candidate with `s1` is suspended, the user interrupts, and the build then passes
- **THEN** no follow-up step is written, `s1` is dropped with `dropped: cancelled`, and the exchange ends `cancelled`

#### Scenario: Interrupt during a failing build before a follow-up
- **WHEN** step 20 ended with calls, the candidate with `s1` is suspended in perception collection, the user interrupts, and the build then fails a guard
- **THEN** no unsteered follow-up step is built, no provider request is sent, `s1` is recorded `failed` with `dropped: cancelled`, the exchange ends `cancelled`, and the client's queue goes to the draft unsent

#### Scenario: Interrupt while rejection drops are written
- **WHEN** the rejection path was chosen with no cancel, `s1`'s `request too large` record is queued, and the user interrupts before the end record is queued
- **THEN** `s1` keeps `request too large`, and the exchange ends `cancelled`, not `done`

### Requirement: Steer keeps the exchange going
When a step completes with no tool calls, ends the exchange for no reason of its own, and an admitted steer is queued, the exchange SHALL continue with one more step that carries it if it passes the request guards. Cancellation, a failure, the step limit and a native-compaction stop SHALL take precedence, a native-compaction stop over the step limit, and the steers are dropped with that reason. When only reserved entries are queued, the engine SHALL wait for their outcomes and decide again.

#### Scenario: Compaction expected but missing
- **WHEN** a native-compaction request past its threshold completes with no calls and no compaction item while steer `s1` is admitted
- **THEN** no step is created, the exchange ends `stopped` with the native-compaction message, and `s1` is recorded `failed` with `dropped: stopped` and returned to the client

#### Scenario: Calibration usage missing
- **WHEN** a native-compaction request in calibration, below the effective threshold, completes with no calls, no compaction item and no calibration usage while steer `s1` is admitted
- **THEN** no step is created, the exchange ends `stopped` with `calibration usage unavailable`, and `s1` is recorded `failed` with `dropped: stopped`

#### Scenario: Collision at the end decision
- **WHEN** two steers with id `s8` and different texts reserve for the same running exchange before either admission commits, the first admission commits, step 20 finishes with no calls while the second reservation is outstanding, the second admission collides, no mandatory stop applies, and the candidate containing the first steer passes every guard
- **THEN** the second reservation is removed and receives the collision error, step 21 lists the first steer exactly once and never lists the second text, and the exchange can end `done` after step 21 completes without calls or further queued steers

#### Scenario: Final answer with a queued steer
- **WHEN** step 20 completes with text and no calls while steer `s3` is queued, and the candidate with `s3` passes every guard
- **THEN** the exchange does not end, step 21 lists `s3`, and the exchange ends after a later step with no calls and no queued steer

#### Scenario: Steer just before the end decision
- **WHEN** steer `s8` is received after step 20's last text delta and before step 20's end decision, step 20 has no calls, and the candidate with `s8` passes every guard
- **THEN** the exchange continues, and step 21 lists `s8`

#### Scenario: Step limit reached
- **WHEN** a steer is queued as the exchange reaches its step limit, and no earlier mandatory stop ended the last step
- **THEN** the exchange stops with the step-limit reason, and the steer's request is recorded `failed` with reason `dropped: step limit`

### Requirement: Exchange closed to steers
When the end decision finds no reserved entry and no admitted steer, or a steered candidate after a step with no calls is rejected, the engine SHALL close the exchange to steers in that same indivisible step, before its end is recorded, and refuse a later `steer` as for an idle engine. The order at the end SHALL be: queued steers settled, the exchange end recorded, the exchange request completed, and only then the engine ready for the next `submit`.

#### Scenario: Reservation open when a candidate is rejected
- **WHEN** step 20 had no calls, the candidate with `s1` fails a guard while `s2` is reserved and its admission waits, and `s3` arrives after the rejection
- **THEN** `s3` is refused `idle`, `s2`'s admission completes and it is then recorded `failed` with `dropped: exchange ended`, `s1` with `request too large`, one candidate was built, and the exchange ends `done`

#### Scenario: Steer just after the end decision
- **WHEN** steer `s9` is received after step 20's end decision closed the exchange to steers
- **THEN** the reply is `error` with `idle: no exchange is running`, nothing is recorded for `s9`, and the exchange ends `done`

### Requirement: Undelivered steers are dropped visibly
When an exchange ends `cancelled`, `failed` or `stopped`, the engine SHALL wait for every reserved entry's outcome, and every admitted steer still queued SHALL have its request recorded `failed` with reason `dropped: <state>`, or `dropped: step limit` for the step limit. An interrupt accepted before the end record is queued SHALL leave drop records already queued unchanged, drop the rest with `dropped: cancelled` and end the exchange `cancelled`. A dropped steer SHALL never be delivered later.

#### Scenario: Interrupt before delivery
- **WHEN** steer `s4` is admitted and queued, the user interrupts before any attachment containing it passes its writer queue-head cancellation check, and no earlier rejection has settled it
- **THEN** `status` for `s4` reports `failed` with reason `dropped: cancelled`

#### Scenario: Interrupt while step-limit drops are written
- **WHEN** the exchange reaches the step limit, with no earlier mandatory stop ending the last step, with admitted steers `s1` and `s2` queued, `s1`'s `dropped: step limit` record is queued and its flush is held, the user interrupts before `s2`'s drop or the end record is queued, and every later flush succeeds
- **THEN** `s1` is recorded `failed` with `dropped: step limit`, `s2` is recorded `failed` with `dropped: cancelled`, the exchange ends `cancelled`, its submit request is `completed` with outcome state `cancelled`, and no further provider request is sent

### Requirement: Steer recovery on reopen
After recovering any torn journal tail and before accepting commands, every consumer opening a session for writing SHALL settle every admitted steer request before finalizing any other admitted request. A steer whose request id is listed by a step record of the steer's own exchange is completed with outcome `{step}`; any other is recorded `failed` with reason `dropped: interrupted`. Every other admitted request keeps the existing recovery to `interrupted` with reason `effect-uncertain`.

#### Scenario: Torn step after a committed steer admission
- **WHEN** the journal contains a committed admission of steer `s7`, followed by an unterminated step record listing `s7`, and the session is reopened for writing
- **THEN** the torn bytes are preserved and truncated before any settlement is appended, `s7` is recorded `failed` with reason `dropped: interrupted`, no committed step lists `s7`, and reopening the resulting journal succeeds without another settlement for `s7`

#### Scenario: Engine dies with a queued steer
- **WHEN** the engine dies while steer `s5` is queued and the session is resumed
- **THEN** recovery records `s5` `failed` with reason `dropped: interrupted`, no step lists it, and it is not dismissed

#### Scenario: Engine dies after attachment
- **WHEN** the engine dies after the record creating `s-00000014` (listing `s6`) committed but before `s6` was completed, and the session is resumed
- **THEN** recovery records `s6` `completed` with outcome step `s-00000014`, and the exchange's own submit request is recorded `interrupted` with reason `effect-uncertain`

#### Scenario: Engine dies before the admission line is complete
- **WHEN** the engine dies before a complete admission line of steer `s7` reached the journal, and the client resends `steer` `s7` after resume
- **THEN** no record of `s7` exists, and the resend is refused with `idle: no exchange is running`

#### Scenario: Engine dies after the admission line but before its flush returned
- **WHEN** the complete admission line of `s7` reached the journal but the engine died before the flush returned, and the client resends `steer` `s7` after resume
- **THEN** recovery records `s7` `failed` with `dropped: interrupted`, and the resend reports that recorded state

#### Scenario: Copied step in a fork
- **WHEN** a fork keeps step `s-00000014` of `x-00000012` listing `s1`, admits a new `s1` for `x-00000020`, and the engine dies before any step lists it
- **THEN** recovery records the fork's `s1` `failed` with reason `dropped: interrupted`

### Requirement: Dropped steers stay visible until dismissed
A dropped steer SHALL stay visible as a `failed` request of kind `steer` with a `dropped` reason in every snapshot, whichever run dropped it, until it is dismissed. `dismiss {id, request}` SHALL record `dismissed: true` on that request, SHALL be idempotent, and SHALL be refused with `not a dropped steer` for any other request.

#### Scenario: Start fails before hello
- **WHEN** the restart that dropped `s5` fails during model discovery, before `hello`, and the engine is then started again
- **THEN** the snapshot shows `s5` `failed` with `dropped: interrupted` and not dismissed

#### Scenario: Dismissed steer
- **WHEN** the client sends `dismiss` for `s5`, and later the engine is started again
- **THEN** the reply is `ok`, `meta/requests/s5` holds `dismissed: true`, and a second `dismiss` for `s5` also replies `ok`

#### Scenario: Dismiss of another request
- **WHEN** the client sends `dismiss` for the completed submit request `r1`
- **THEN** the reply is `error` with `not a dropped steer`, and nothing is recorded

### Requirement: Steers and rewind
A rewind that removes a step SHALL remove its steer list with it. The steer's `meta/requests` record SHALL stay, so the id is never delivered again.

#### Scenario: Rewind past delivery
- **WHEN** the session is rewound to before `s-00000014`
- **THEN** no request contains `use the fake clock`, a resend of `steer` `s1` reports its recorded state, and nothing runs
