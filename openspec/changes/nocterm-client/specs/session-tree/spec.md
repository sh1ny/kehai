## MODIFIED Requirements

### Requirement: Journal-only rewind
Rewind to turn K SHALL be one appended `rewind` record whose value is K, with K at least the origin turn and less than the current turn. Every top-level subtree except `meta` takes its value at the end of turn K. `meta` keeps its current value. The current turn becomes K. History is never edited. Rewind does not alter workspace files or external effects. When the rewind restores steps or exchanges as `running`, the writing engine settles them with records that follow the `rewind` record in the same writer entry, as the turn-steering capability states.

#### Scenario: Rewind removes later turn-anchored state
- **WHEN** turn 2 sets `scratch/goal`, turn 3 sets `body/t3/user`, changes `scratch/goal`, and records request `q1` in `meta/requests`, and then the session is rewound to turn 2
- **THEN** `body/t3` is absent, `scratch/goal` holds its end-of-turn-2 value, `meta/requests/q1` is still present, the current turn is 2, and the journal grew by exactly one `rewind` line with every earlier line unchanged

#### Scenario: Invalid rewind target is rejected
- **WHEN** a rewind targets the current turn, a later turn, a negative turn, or a turn before a fork's origin turn
- **THEN** it fails with `invalid rewind target` naming the allowed range, and nothing is appended

#### Scenario: Rewind survives replay
- **WHEN** a session with two successive rewinds and new turns after each is reopened
- **THEN** the materialized tree equals the engine's tree before closing

#### Scenario: Rewind that restores a running exchange
- **WHEN** the session is rewound into turn 12 of exchange `x-00000012`, which was running at the end of turn 12, its step `s-00000012` was `completed` at the end of turn 12, and no other node restored by the rewind is `running`
- **THEN** the journal grew by the `rewind` line followed by one settling `merge` for `x-00000012`, and every earlier line is unchanged

### Requirement: Request admission and outcome correlation
An effectful request SHALL be admitted by one serialized conditional operation that records `meta/requests/<id>` (fingerprint, state `admitted`) before any effect. It tells the caller whether it newly admitted the request. A known id with the same fingerprint returns the recorded state and outcome, appending nothing. A different fingerprint is a collision. Outcomes are recorded on the same node. These records survive rewind. Two exceptions SHALL apply: `dismiss` is idempotent on its target, its id is transport correlation only, and it is not admitted; and a new `steer` found stale at its queue head is recorded directly `failed`, never `admitted`.

#### Scenario: Duplicate after rewind is not re-executed
- **WHEN** request `q1` was admitted and completed in turn 3, the session is rewound to turn 2, and `q1` arrives again with the same fingerprint
- **THEN** the engine returns state `completed` with the recorded outcome, runs no effect for it, and appends no record

#### Scenario: Simultaneous duplicate admissions
- **WHEN** two callers concurrently admit `q2` with the same fingerprint
- **THEN** exactly one is told it newly admitted `q2`, the other receives the existing `admitted` state without permission to execute, and the journal holds exactly one admission record for `q2`

#### Scenario: Request id collision
- **WHEN** a request arrives with an id already recorded under a different fingerprint, including concurrently with that id's first admission
- **THEN** it is rejected with `request id collision` naming the id, and nothing is appended for it

#### Scenario: Dismiss is not admitted
- **WHEN** `dismiss {id: d1, request: s1}` and then `dismiss {id: d1, request: s2}` arrive for two dropped steers
- **THEN** both are applied, no `request id collision` is reported, and `meta/requests/d1` does not exist

### Requirement: Resume finalizes interrupted requests
Opening a session for write SHALL find every request whose state is `admitted` before accepting any command. It first settles each one of kind `steer`: when a step record of the steer's own exchange lists its request id, the request is recorded `completed` with that step, and otherwise `failed` with reason `dropped: interrupted`. It then records every other admitted request as `interrupted` with reason `effect-uncertain`. It reports both counts. It never re-executes a recorded request, tool or provider call.

#### Scenario: Admitted request becomes interrupted
- **WHEN** a session is closed abruptly with submit request `q7` admitted without an outcome, no other request is admitted, and the session is reopened for write
- **THEN** before the open returns, `meta/requests/q7` has state `interrupted` and reason `effect-uncertain`, the open result reports 1 interrupted request, and a later duplicate of `q7` returns `interrupted` without executing

#### Scenario: Recovery append fails
- **WHEN** appending the `interrupted` finalization fails because of a storage error
- **THEN** the open fails with that storage error and the session accepts no commands

#### Scenario: Delivered steer settled
- **WHEN** a session is closed abruptly after step `s-14` of exchange `x-00000012` listed steer `s1`, and before `s1` was completed
- **THEN** before the open returns, `meta/requests/s1` is `completed` with step `s-14`, and it is not counted as interrupted

#### Scenario: Undelivered steer dropped
- **WHEN** a session is closed abruptly with steer `s2` admitted for exchange `x-00000012` and listed by no step of that exchange
- **THEN** before the open returns, `meta/requests/s2` is `failed` with reason `dropped: interrupted` and is not dismissed

#### Scenario: Fork reuses a steer id
- **WHEN** a fork keeps step `s-14` of exchange `x-00000012`, which lists steer `s1`, then admits a new steer `s1` for exchange `x-00000020` and is closed abruptly before any step lists it
- **THEN** on reopen the fork's `s1` is `failed` with reason `dropped: interrupted`, because no step of `x-00000020` lists it

#### Scenario: Recovery cut partway
- **WHEN** reopening settles steer `s2` as dropped, the process dies before it settles steer `s3`, and the session is reopened again
- **THEN** `s3` is settled by the second open, and both `s2` and `s3` are `failed` with `dropped: interrupted` and not dismissed

## ADDED Requirements

### Requirement: Stale steer recorded as failed
A new `steer` whose exchange is not running at its admission's queue head SHALL be recorded in one serialized operation directly as `failed` with `dropped: stale exchange`, with its fingerprint and no `admitted` interval; a later duplicate returns that state.

#### Scenario: Duplicate of a stale drop after reopen
- **WHEN** steer `s3` was recorded `failed` as a stale drop, the session is reopened, and `s3` arrives again with the same fingerprint
- **THEN** recovery left `s3` unchanged, the reply is the recorded `failed` state, and nothing is appended
