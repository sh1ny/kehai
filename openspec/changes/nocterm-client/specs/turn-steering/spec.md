# Spec Delta

## Purpose

Lets a user add input to a running exchange without interrupting it. A steering message is admitted durably, attached to the next step of the exchange as user input, and never lost silently when the exchange ends first or the engine dies.

## ADDED Requirements

### Requirement: Steer admission
A `steer {id, text, exchange}` with a new id SHALL be admitted only while the named exchange is the running one; steering an idle engine or a different exchange, or a 17th queued or reserved steer for one exchange, SHALL be refused without recording anything.

#### Scenario: Idle engine
- **WHEN** no exchange is running and the client sends `steer`
- **THEN** the reply is `error` with `idle: no exchange is running`, and nothing is recorded

#### Scenario: Stale exchange
- **WHEN** the client sends `steer` naming `x-00000012` while `x-00000015` is running
- **THEN** the reply is `error` with `stale: x-00000015 is running`, and nothing is recorded

#### Scenario: Too many queued steers
- **WHEN** 16 steers are queued for the running exchange and a 17th arrives
- **THEN** the reply is `error` with `too many queued steers`, and nothing is recorded for it

### Requirement: Known steer ids answered first
A `steer` SHALL first look its id up, as `submit` does: a known id SHALL be answered with its recorded state, or the collision error when the fingerprint differs, before any other check. The fingerprint covers the type `steer`, the id, the exchange key and the text.

#### Scenario: Duplicate steer
- **WHEN** `steer` id `s1` is sent twice with the same text
- **THEN** one request record exists, the second reply reports its recorded state, and `s1` is listed by at most one step

#### Scenario: Duplicate after the exchange ended
- **WHEN** `s1` was delivered by `s-00000014`, exchange `x-00000012` has ended and no exchange runs, and the client sends `steer` `s1` with the same text and exchange
- **THEN** the reply reports `completed` with step `s-00000014`, not `idle`

#### Scenario: Duplicate while the queue is full
- **WHEN** 16 steers including `s3` are queued for the running exchange and the client sends `steer` `s3` again
- **THEN** the reply reports `s3`'s state `admitted`, not `too many queued steers`

#### Scenario: Collision while idle
- **WHEN** no exchange runs and the client sends `steer` `r1`, where `r1` is a recorded `submit`
- **THEN** the reply is the collision error, not `idle`

### Requirement: Steer request record
The engine SHALL check the exchange, take the next order number and add a reserved entry to the exchange's queue in one indivisible step, then write one `meta/requests/<id>` record, before the reply, holding state `admitted`, kind `steer`, the exchange key, the text and the order number. That record is the queued steer. Order numbers count reservations from 1, and a failed reservation leaves a gap.

#### Scenario: Admitted steer
- **WHEN** exchange `x-00000012` is running and the client sends `steer` id `s1` with text `use the fake clock` for it
- **THEN** the reply is `admitted`, and `meta/requests/s1` holds state `admitted`, kind `steer`, exchange `x-00000012`, the text and order 1, written as one journal record

### Requirement: Steer reservation outcomes
A reserved entry SHALL become eligible for a step only when its own admission record was appended. When the admission finds an existing request with that id or throws a collision, the entry SHALL be removed, its text SHALL NOT be listed by any step, the reply SHALL be that outcome, and the exchange goes on.

#### Scenario: Collision on a reserved steer
- **WHEN** steer `s1` is reserved while `meta/requests/s1` already holds a `submit` with another fingerprint
- **THEN** the reply is the collision error, the entry is removed, and no step lists `s1`

#### Scenario: Duplicate of a delivered steer
- **WHEN** `s1` is listed by `s-00000014` and the client sends `steer` `s1` again during step 15
- **THEN** the reply reports `completed`, and the record creating `s-00000016` does not list `s1`

### Requirement: Steer admission write failure
When the admission append or its flush fails, or the engine no longer owns the session, the writer SHALL become broken as for any failed append, the engine SHALL stop on the storage error, and the entry SHALL never be listed.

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
Before each step of an exchange other than its first, the engine SHALL wait until no entry of that exchange is reserved, then take every admitted steer of that exchange, in order number, and list them as `steers: [{request, text}]` in the single journal record that creates `body/steps/<step>`. That record is the commit point: a steer is delivered exactly when a step record lists it. Each listed request SHALL then be completed with outcome `{step}`.

#### Scenario: Delivery after tool calls
- **WHEN** a steer is admitted while step `s-00000013` runs `dart test`, and that step then completes with the call
- **THEN** the record creating `s-00000014` lists `s1` and its text, and `meta/requests/s1` is then `completed` with outcome step `s-00000014`

#### Scenario: Two steers
- **WHEN** steers `s1` then `s2` are queued before the same boundary
- **THEN** both are listed on the same step record, `s1` first

#### Scenario: Steer arriving during the step
- **WHEN** steer `s2` is admitted after the record creating `s-00000014` was committed
- **THEN** `s2` is not attached to `s-00000014` and waits for the next step

### Requirement: Steers never cancel running work
A steer SHALL NOT cancel a running model stream or tool call.

#### Scenario: Steer during a tool call
- **WHEN** steer `s1` is admitted while step 13 runs `dart test`, which takes 40 s
- **THEN** `dart test` runs to its end, and `s1` is listed by step 14

### Requirement: Steers in requests
A step's steers SHALL be user input to that step. Every request built for a step, and every later request rebuilt from the tree, SHALL place the step's steers as user messages, in list order, after the previous step's call outputs and before the step's own model output. The generated sensorium item SHALL stay the last item of each request.

#### Scenario: Request for the steered step
- **WHEN** the request for `s-00000014` is built with `s1` attached
- **THEN** its items end with step 13's call output, the user message `use the fake clock`, then the sensorium item

#### Scenario: Rebuilt after completion
- **WHEN** a later exchange's request is built from a tree where `s-00000014` lists `s1`
- **THEN** `use the fake clock` appears once, after step 13's call output and before step 14's output

### Requirement: Steers in rebuilt history
Steers SHALL be projected for every step that lists them, whatever the step's final state. Steers of steps before a selected native compaction boundary, and of the boundary step itself, SHALL be left out with the rest of the compacted history.

#### Scenario: Steered step failed
- **WHEN** `s-00000014` lists `s1` and ends `failed`, and a later request is built
- **THEN** the user message `use the fake clock` is still in the request, at the same position, and step 14's output is not

#### Scenario: Compaction boundary after the steer
- **WHEN** the selected compaction boundary is at `s-00000016` and `s-00000014` lists `s1`
- **THEN** no request built after the boundary contains `use the fake clock` outside the compacted item

### Requirement: Steers of an exchange that lost ownership
When the guarded record creating a step is refused because the exchange is no longer running, the writer SHALL stay usable, every steer the record listed and every other admitted steer of that exchange SHALL be recorded `failed` with reason `dropped: stale exchange` in the same run, and the exchange SHALL stop without an end record.

#### Scenario: Exchange removed before the steered step
- **WHEN** steer `s1` is admitted for `x-00000012`, and before the record creating `s-00000014` is appended the exchange is no longer `running`
- **THEN** that record is refused, `s1` is recorded `failed` with `dropped: stale exchange`, the writer accepts later records, and no step lists `s1`

### Requirement: Steer settlement behind the step record
Each listed request SHALL be settled by an operation enqueued right behind the step record, with nothing else between them, decided at the writer's queue head: it completes the request with outcome `{step}` when the step exists and lists it, and otherwise records it `failed` with `dropped: stale exchange`.

#### Scenario: Rewind queued behind the step record
- **WHEN** a rewind removing `s-00000014` is enqueued while the record creating `s-00000014` (listing `s1`) is being appended
- **THEN** `s1` is completed with outcome step `s-00000014` before the rewind is appended, and a reopen after the rewind keeps `s1` completed

### Requirement: Steer keeps the exchange going
When a step completes with no tool calls and an admitted steer is queued, the exchange SHALL continue with one more step that carries it. When only reserved entries are queued, the engine SHALL wait for their outcomes and decide again. The step limit still applies.

#### Scenario: Collision at the end decision
- **WHEN** step 20 completes with no calls while steer `s8` is reserved, and its admission is a collision
- **THEN** no step 21 is created, the exchange ends `done`, and the reply for `s8` is the collision error

#### Scenario: Final answer with a queued steer
- **WHEN** step 20 completes with text and no calls while steer `s3` is queued
- **THEN** the exchange does not end, step 21 lists `s3`, and the exchange ends after a later step with no calls and no queued steer

#### Scenario: Steer just before the end decision
- **WHEN** steer `s8` is received after step 20's last text delta and before step 20's end decision, and step 20 has no calls
- **THEN** the exchange continues, and step 21 lists `s8`

#### Scenario: Step limit reached
- **WHEN** a steer is queued as the exchange reaches its step limit
- **THEN** the exchange stops with the step-limit reason, and the steer's request is recorded `failed` with reason `dropped: step limit`

### Requirement: Exchange closed to steers
When the end decision finds no reserved entry and no admitted steer, the engine SHALL close the exchange to steers in that same indivisible step, before its end is recorded, and refuse a later `steer` as for an idle engine. The order at the end SHALL be: queued steers settled, the exchange end recorded, the exchange request completed, and only then the engine ready for the next `submit`.

#### Scenario: Steer just after the end decision
- **WHEN** steer `s9` is received after step 20's end decision closed the exchange to steers
- **THEN** the reply is `error` with `idle: no exchange is running`, nothing is recorded for `s9`, and the exchange ends `done`

### Requirement: Undelivered steers are dropped visibly
When an exchange ends `cancelled`, `failed` or `stopped`, the engine SHALL wait for every reserved entry's outcome, and every admitted steer still queued SHALL have its request recorded `failed` with reason `dropped: <state>`, or `dropped: step limit` for the step limit. A dropped steer SHALL never be delivered later.

#### Scenario: Interrupt before delivery
- **WHEN** the user interrupts the exchange while steer `s4` is queued
- **THEN** `status` for `s4` reports `failed` with reason `dropped: cancelled`

### Requirement: Steer recovery on reopen
The writing open of a session SHALL settle every admitted steer request before any other recovery, for every consumer that opens a session for writing. A steer whose request id is listed by a step record of the steer's own exchange is completed with outcome `{step}`; any other is recorded `failed` with reason `dropped: interrupted`. Every other admitted request keeps the existing recovery to `interrupted` with reason `effect-uncertain`.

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
