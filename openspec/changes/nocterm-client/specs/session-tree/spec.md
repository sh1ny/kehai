## MODIFIED Requirements

### Requirement: Resume finalizes interrupted requests
Opening a session for write SHALL find every request whose state is `admitted` before accepting any command. It first settles each one of kind `steer`: when a step record of the steer's own exchange lists its request id, the request is recorded `completed` with that step, and otherwise `failed` with reason `dropped: interrupted`. It then records every other admitted request as `interrupted` with reason `effect-uncertain`. It reports both counts. It never re-executes a recorded request, tool or provider call.

#### Scenario: Admitted request becomes interrupted
- **WHEN** a session is closed abruptly after admitting `q7` with no outcome, and is reopened for write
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
