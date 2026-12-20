# ADR 0020: RPC v1 additions, live selection, session grants and steering

Status: accepted (design review closed by owner decision at round 260; see the change's review.md)
Supersedes: only the clauses named below, in ADRs 0001, 0002, 0005, 0008, 0011, 0013 and 0015, and one rule of the main `tool-permissions` spec

## Context

M2 entry 4, [`nocterm-client`](../../openspec/changes/nocterm-client/design.md), adds a fullscreen terminal client. The client needs four engine capabilities that protocol v1 lacks: an "allow for this session" answer, a live model and effort switch, steering of a running exchange, and bounded reads of a call's stored result for tool cards. The governing contract is the change's design (D9 to D13 and D23) and its delta specs. This ADR records the reviewed design, not delivered behaviour.

Following [ADR 0016](0016-session-local-scratch-and-bounded-sensorium.md)'s pattern, it names each clause it narrows. Every other clause of the ADRs below stays in force. The journal format stays v1 and RPC stays protocol v1: every addition is an optional field or a new command.

## Decision

### Narrowed clauses

- **ADR 0013, step ordering.** A step built as a steered candidate has its request built and guarded before its step record. ADR 0013's rule that a step records `effort` "before request construction or streaming" becomes "before any provider request or streaming" for such a step. Every admitted step still records the exchange's `effort` beside `model` in its single admission `set`, and no provider request for a step is sent before that record (C50).
- **ADR 0013, selection scope.** "Every request of a run uses it unchanged" becomes "every request of an exchange". `select` joins the precedence for later exchanges; the start-up and resume precedence is unchanged. A child inherits the launching exchange's selection.
- **ADR 0008, recovery.** Recovery of every admitted request as `effect-uncertain` gains one exception: the writing open settles steer requests first, from the step records of their own exchange.
- **ADR 0008, admission.** A new request id is recorded `admitted`, with one exception: a new `steer` whose exchange is found stale at its writer queue head is recorded directly `failed` with `dropped: stale exchange`, with no `admitted` record before it; a later duplicate returns that recorded outcome.
- **ADR 0015, continuity refusal.** Reasoning items of a step recorded under another model are left out rather than forwarded or refused, before the existing checks run (without a boundary also for another provider or route, where nothing is checked today). Compaction items keep the refusal, and a model switch is refused while the selected boundary belongs to another model.
- **ADR 0001, session state.** The grant table is a run-local capability, not session state. The tree holds the audit record of every grant and every use.
- **ADR 0002, result cuts.** Only the projection composer cuts result bytes, with one exception: an RPC `result` reply may cut one overlong line to its encoded limit, marked `cut: true`. Stored bytes, model-facing composition and `read_more` are unchanged.
- **ADR 0011, protocol and projection.** v1 gains the commands `select`, `steer`, `result` and `dismiss`, the prompt fields `choices` and `grant`, new `hello` fields and the optional step field `steers`. The rule that a failed or cancelled step contributes nothing to later requests narrows: its steers still do.
- **ADR 0005, request correlation.** `dismiss` is a flag on its target steer request, not an admitted request of its own.
- **Main `tool-permissions` spec.** Allow rules beyond the built-in list come only from the user configuration file, with one addition: session grants are a separate, run-local source that applies only where a prompt would open, after `--yolo`.

### Session grants

Session grants live only in engine-run memory. A grant is installed only after its granting record commits, is cleared by a rewind, is matched only where a prompt would otherwise open, and is never offered for `bash` on PowerShell; file-tool grants are offered there (C3).

A grant binds the canonical program path and directory, not the executable's contents. The path check and the process start are separate system calls, so a retarget between them, or new bytes at the same path, is outside the guarantee (C32).

### Live selection

An exchange uses one model and effort selection for all of its steps and retries. For child launches the exchange's model is the parent model of role resolution (inherited roles and unmapped aliases); configured role aliases keep their models, and effort always comes from the exchange. `select` affects only later exchanges, and a model switch is accepted only while no exchange runs (C4).

### Steering

- A steer is delivered exactly when a step's creating record lists it. A queued steer exists only in `meta/requests` (C5).
- Delivery is journal delivery, not evidence that the provider received it: cancellation or a crash between the step record and the provider request leaves the steer delivered, and no client or record claims provider receipt (C42).
- A step's steers are user input and are projected whatever the step's final state, unlike the rest of a failed or cancelled step, except for steps at or before a selected compaction boundary, whose steers go with the compacted history (C11).

### Rewind

Every `rewind` record, through any writer method, is refused while any exchange runs, a grant reservation is held or the driver is busy. A `submit` admission re-checks the turn and selection at its queue head against a rewind accepted earlier. The same queue entry settles every `running` step and exchange the rewind restores, and a covered call made under an older grant generation is refused (C28).

### Known gaps this change does not repair

- **Line-client answer correlation (C73).** A withdrawal clears the line client's in-flight flag, so a late refusal for a withdrawn prompt can settle the next prompt's answer and allow two answers in flight, including two for the same continuously active prompt. The fullscreen client has its own answer slot. The line-client prompt requirement and the shared-destination rule (C124) name this as one of the line client's exceptions.
- **Line-client Ctrl-C guard (C125).** The guard belongs to the exchange, not to the interrupt's reply: when an exchange ends before its interrupt's reply, a Ctrl-C in the next exchange sends a second `interrupt` while the first is outstanding. The fullscreen client keeps one interrupt in flight (C69); C124 names this as a line-client exception.
- **Windows console termination (C132).** On a console close, logoff or shutdown event, Windows may end the client before shutdown finishes. Console modes are restored and the engine's input closed first, but the transcript and unsent text not yet written are lost, with no history file to recover them.

## Consequences

- Clients that ignore the new fields keep working; the line client gains none of the new commands.
- Steering, grants and selection are testable at the engine seams (writer, gate, driver, request builder, RPC server) without a terminal.
- The grant table's lifetime is the engine run, so a restart asks again.
