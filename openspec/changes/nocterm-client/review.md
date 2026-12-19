# Review

## Metadata

- **Round:** 6
- **Prior round:** REVISE. Two blocking findings, fourteen moderate findings and three suggestions.
- **Reviewer:** cross-model CLI (omp, openai-codex/gpt-6.3-astra)
- **Reviewed:** `proposal.md`, FULL-tier `design.md`, all ten capability deltas, `design/screens.html` and the previous `review.md`. Checked the corresponding main requirements, relevant provisions of ADRs 0001, 0002, 0004, 0005, 0007, 0008 and 0010–0016, architecture, M2 roadmap and Specwright review schema. Inspected cited implementation ranges in RPC, loop, permissions, shell proof, direct execution, tool runtime, prompt handling, child launch and relay, session writer, result reader, CLI startup and client code. Also inspected `lib/src/session/write_gate.dart` and consulted both named Dart skills.
- **Scope:** Static architecture review. Source and ADR inspection was targeted. External nocterm source was not inspected. No implementation or tests were run. The available tools did not provide `git ls-files` for independent tracking verification.

## Findings

### Critical (blocking)

#### C1. The proposed steer settlement sequence does not establish exclusive writer ordering

**References:** D12, C25; `turn-steering` → Steer settlement behind the step record; `lib/src/loop/driver.dart:1184-1202`; `lib/src/session/write_gate.dart:6-48`; `lib/src/session/writer.dart:824-865`; ADRs 0008 and 0016.

D12 now explicitly requires that the step record and all its steer settlements enter the writer's queue without an intervening operation.

> The driver enqueues the guarded step record and, with no `await` in between, one settlement operation per listed steer, so nothing else can enter the writer's queue between them.

The existing driver does not enqueue directly into the writer. `_applyForExchange` passes each operation through `runtime.writeGate.run`. The gate admits at most 48 concurrent operations and waits asynchronously for a permit when saturated.

Calling several gated operations synchronously therefore does not guarantee that they all reach the writer synchronously. Some can be waiting at the gate while earlier operations have already entered the writer.

The distinction matters for other writer consumers, including the rewind that D12 expressly promises cannot intervene. Bypassing the gate for these operations is not an implicit solution either: the writer has its own pending-operation limit, and the gate exists to keep ordinary callers below it.

Consider a step carrying 16 steers when only one gate permit is free. The step can reach the writer while its settlements remain outside it. A rewind admitted directly to the writer in between can remove the step before the settlements examine the tree.

The proposed settlement then records a drop for a steer that already met the design's delivery criterion.

**Consequence:** The same committed step can produce different delivery outcomes depending on whether recovery or a delayed settlement examines it. The revised design still does not establish its central ordering guarantee.

**Required resolution:** Specify an actual serialization mechanism at the writer boundary. For example, admit one gated writer operation that owns the guarded step append and the following individual settlement appends, retaining the existing four-field journal and recovery rules. Define how a partial storage failure stops that operation. Exercise a saturated write gate, a queued rewind, multiple steers and recovery after each committed record.

#### C2. A session grant can survive a rewind through an outstanding permission decision

**References:** D9, C3, C24; State & Ownership; `tool-permissions` → Grant lifetime, Grant reservations, Covered call records; `lib/src/tools/runtime.dart:747-770`; ADR 0016.

The design requires a committed rewind to clear every session grant. It also permits a grant reservation to exist before the granting record reaches the writer.

Neither the reservation nor a previously matched permission decision carries the identity of the grant-table generation in which it was obtained.

Two cases remain undefined:

1. The gate reserves a slot for an `allow-session` answer. A rewind commits and clears the table before the granting record reaches its queue-head decision. The old reservation subsequently reaches its commit callback.
2. A covered call matches an installed grant. A rewind commits and clears that grant before the covered call's `running` record reaches its queue-head decision.

Clearing the table alone does not invalidate either decision. In the first case an old reservation can reinstall a grant after the rewind. In the second, a call can proceed without a prompt under an authorization the rewind has already revoked.

The existing runtime separates the permission stage from the `running` mutation. The new cancellation cutoff addresses cancellation, but it does not address this separate invalidation event.

D12 observes that there is no current caller rewinding a running exchange. That observation does not establish a general exclusion rule. The revised specifications explicitly require behavior under concurrent rewind, and the design includes background work and independently queued writer operations.

**Consequence:** The engine can run a call without a prompt after the design says its authority has been revoked. This is an authorization failure, not merely an inaccurate audit record.

**Required resolution:** Define a rewind cutoff for reservations and covered-call decisions. Either serialize rewind against all outstanding permission decisions or invalidate them at the writer's queue head using a run-local grant generation. Specify the outcome when invalidation wins, and ensure the granting record, covered-call record and live table agree. Include both interleavings above and a rewind after a granting record has passed its cutoff.

### Moderate

#### M1. The RPC grant item still cannot supply the working directory the client must display

**References:** D9, D10; `engine-rpc` → Permission prompts carry their choices; `terminal-client` → Grant program shown; `lib/src/permissions/gate.dart:201-242`; screens 3 and 8.

The fullscreen specification now explicitly requires the canonical program path and working directory to be shown **from the grant item**.

The specified item remains:

```text
{kind: prefix, argv, proposed, program}
```

There is no directory field.

The existing prompt input is not an equivalent substitute. `_promptInput` can omit the resolved target when the named path already identifies it and can express an inside-workspace target as a relative path. A command with no explicit `cwd` can therefore have neither a `cwd` nor a `target` field in the prompt input.

The gate possesses the canonical directory, but the specified wire contract does not convey it.

**Consequence:** A thin RPC client cannot reliably show the canonical directory to which the granting decision is bound. Reconstructing it locally would duplicate engine authority and can produce a different answer.

**Required resolution:** Add the canonical directory to the prefix-grant item. Update the RPC example and client scenario to assert it, including an omitted `cwd` and a directory reached through a link.

#### M2. The cancellation requirements still contradict the queue-head cutoff

**References:** D9; `tool-permissions/spec.md` → Grant reservation owner, Grant reservations; design Failure & Visibility → Granting decision.

The reservation-owner requirement states:

> A cancelled call SHALL release its reservation and record no `scope: session`.

The following requirement explicitly allows the opposite after the writer takes the record. Its held-flush scenario requires the grant to be installed even though the call ends cancelled.

The failure table also says that cancellation after the gate chooses a grant produces `scope: none` without qualifying the cutoff.

The detailed decision and held-flush scenario are consistent with ADR 0016. The unconditional statements are not.

**Consequence:** An implementation can pass one cancellation acceptance case while necessarily violating another. A cleanup path following the unconditional rule could revoke an installed grant despite the committed granting record.

**Required resolution:** Restrict the reservation-owner statement and failure-table entry to cancellation before the writer's queue-head decision. Retain the held-flush rule unchanged.

#### M3. The paste contract conflicts with the reader's unconditional trailing-ESC timeout

**References:** D3, D22, C8, C17; `terminal-input` → Reader times a trailing Esc, Lone Esc, Paste arrives as one event.

The reader holds every acquisition-ending ESC and can emit `esc-timeout`. The decoder's lone-Esc requirement says that token produces an Esc key.

The paste requirement independently requires the end marker to work across reads and a paste to remain one event. Neither requirement gives paste mode precedence over the timeout rule.

Consider an already recognised paste whose ending marker is split immediately after its ESC, with the continuation arriving after 50 ms.

Emitting an ordinary Esc key at that point violates paste isolation. Treating the ESC as ordinary pasted text instead prevents the following `[201~` from closing the paste. The decoder may then absorb subsequent keyboard input into the unfinished paste.

D3 acknowledges the timing ambiguity for recognising an opening marker. That is different from the case where the decoder already knows it is inside a paste.

**Consequence:** A delayed end marker can leave the composer unable to receive ordinary keys or allow an Esc action to escape from pasted input.

**Required resolution:** Define timeout handling inside recognised paste and oversized-paste discard states. Preserve an incomplete end-marker candidate there without emitting keyboard actions. Test a delayed split end marker, an embedded ESC that is not a marker, and recovery after an oversized paste.

#### M4. The delivery state machine dismisses dropped steers earlier than the specification permits

**References:** D14; Client queue and pending sends diagram; `terminal-client` → Steering from the composer, Dismissal follows user action.

The prose and scenarios now correctly prohibit automatic dismissal when an in-run dropped steer is returned to the draft.

The state diagram still says:

```text
ST --> R0: dropped (whole payload to draft front, dismissed)
```

There is no state representing the restored but unacknowledged text.

There is also a related ownership gap. After reconciliation, a returned steer is no longer a pending send. The next resync lists all undismissed dropped steers except the client's pending sends. That includes the steer already restored into this client's draft.

**Consequence:** An implementation following the diagram can reproduce the previous crash-loss defect. An implementation following the prose alone can offer the same text through Alt+U while it is already present in the draft, allowing duplicate restoration and premature dismissal.

**Required resolution:** Represent the in-run returned, unacknowledged steer explicitly by request id. Exclude it from duplicate recovery presentation while its draft copy remains owned by this client. Update the diagram and add scenarios for resync after restoration, admission of the restored payload and clearing the draft.

#### M5. The client cannot always reconcile a queued submit with admission and completion arriving in reverse observation order

**References:** D14, C20; `terminal-client` → Pending sends, Queued input and steering; `lib/src/rpc/server.dart:235-249,276-301`; `lib/src/client/mirror.dart:29-50`.

The revised design correctly says that a snapshot cannot settle an unanswered send. It also says exchange completion learned from a snapshot automatically submits the queue once.

The pending-send scenarios cover an admission visible in a snapshot before its reply. They do not cover a **completed submit** visible before its admission reply, with text already queued for that exchange.

The client allows one pending submit. At this point it must both retain that pending submit until its reply and process the completed exchange. The design has no transition defining whether the queued submission is deferred, how the completion is remembered, or what happens to text entered during that interval.

The queue diagram enters the running state immediately upon sending a submit, even before the engine supplies the exchange key. A refusal of that initial submit also has no defined disposition for text already queued behind it.

**Consequence:** The client can leave queued input stranded, issue a second submit while its own pending limit is occupied, or start a new exchange after the original prompt was refused.

**Required resolution:** Define the awaiting-admission state separately from a known running exchange. Specify how completion observed before the reply is retained and processed after correlation. Add cases for a completed snapshot before the reply and a refused initial submit with a non-empty queue.

#### M6. `dismiss` has no stated relationship to the existing effectful-request correlation contract

**References:** D12; `engine-rpc` → Dismiss command; `turn-steering` → Dropped steers stay visible until dismissed; main `session-tree` → Request admission and outcome correlation; ADR 0005.

`dismiss {id, request}` durably mutates the tree. The design specifies idempotence for repeated dismissal of the same target, but does not define the meaning of its own `id`.

The existing effectful-request contract distinguishes a matching duplicate from a collision and preserves correlation across rewind. D12 explains that treatment for `steer`, but not for `dismiss`.

In particular, the behavior of these two commands is unspecified:

```text
dismiss {id: d1, request: s1}
dismiss {id: d1, request: s2}
```

A repeated target being harmless does not settle reuse of a command id for a different target.

**Consequence:** Two implementations can disagree about whether the second command must be rejected or whether it may hide another undelivered steer. A client cannot safely interpret an uncertain dismissal acknowledgement.

**Required resolution:** Define whether `dismiss.id` is a durable effectful request id or only transport correlation. If it is durable, specify fingerprint, collision, recovery and replay behavior. If dismissal is an exception, document the narrow exception against ADR 0005 and the main requirement, and explain how retries remain target-safe.

#### M7. The result-page cache bound can be bypassed by retained transcript projections

**References:** D5, D6, D13; State & Ownership; Resource Bounds → Height and wrap cache, Result pages; `terminal-client` → Card output reads.

The result cache holds at most 64 pages. The transcript projection separately retains wrapped lines keyed by block, revision and width.

The design does not specify whether wrapping an unfolded card retains its fetched output in the block or its wrapped-line cache after the page is evicted. It also does not specify the representation of the unfetched part of an unfolded card.

A session with many large results can therefore accumulate rendered page contents outside the nominal page cache as the user scrolls. A page may be evicted from the 64-page cache while its strings or rendered runs remain reachable from the block cache.

Conversely, removing the lines without preserving scroll geometry changes the positions of cards above the viewport.

**Consequence:** The visible-window read policy can pass while client memory grows with every result page ever visited, or scrolling jumps when old pages are evicted.

**Required resolution:** Define whether page text and derived wrapped lines share eviction ownership. Retain only the metadata needed to represent unloaded ranges and preserve the scroll anchor. Exercise scrolling through more than 64 pages at one width, eviction and return to an earlier page.

#### M8. An oversized paste can become an uneditable draft

**References:** D14; `terminal-input` → Draft size bound, Large paste chip, Draft editing and history; `terminal-client` → Sends checked against the line limit.

The client accepts a paste up to 4 MiB, represents a large paste as one chip and refuses an encoded command above 1 MiB.

The specified chip operations are submission and whole-chip deletion. The refusal behavior tells the user to edit the draft, but there is no operation for opening a chip, editing its contents or splitting it into smaller messages.

For example, a 1.5 MiB single paste fits the editing budget and becomes one chip. Enter refuses it. Backspace removes the entire paste.

**Consequence:** A legal input can enter a state where the user cannot correct the oversized portion inside the client. The promised recovery by editing is unavailable for the most likely source of an oversized draft.

**Required resolution:** Provide an explicit way to expand a chip into editable draft text, preserving the existing budget, or specify an equivalent lossless way to divide it. Add a refusal-and-edit scenario using one oversized chip.

#### M9. Engine-output accounting still omits the largest reliable producer

**References:** D13; Resource Bounds → Engine output to the client; `lib/src/rpc/pump.dart:91-159`; `lib/src/rpc/server.dart:235-249`; ADR 0011.

The revised table correctly describes the reliable limit as backpressure rather than an allocation cap. It then accounts for outstanding prompts, four result replies and replies to commands read before the pause.

It omits the reliable snapshot.

`_snapshot()` materializes the complete tree, constructs a second `SessionTree` for status projection and returns the tree in the snapshot event. The pump's materialization reservation is not the final encoded size of that snapshot.

This change makes snapshots larger. Each admitted steer keeps its text in `meta/requests`; delivered steers also appear in step records. Dismissing a dropped steer retains its text. A long-lived session can therefore hold considerably more data than the 4 MiB client editing bound or any single RPC input line.

**Consequence:** The table's description of outstanding reliable output as bounded by its listed producers is incomplete. A slow client or restart can require complete-tree copies and an encoded snapshot far larger than the listed payloads.

**Required resolution:** Account explicitly for one pending or materializing full snapshot and its transient copies, separately from the command backpressure threshold. State the dependence on session size and how the design behaves at 10× and 100×. Do not introduce a new transfer protocol merely to repair the accounting.

#### M10. The clipboard timeout does not establish bounded shutdown ownership

**References:** D15, D19, C22; `terminal-client` → Clipboard start at shutdown; Resource Bounds → Clipboard operations.

The new shutdown scenario covers a helper that appears after 500 ms. The design waits up to one second for a pending start, then notes the failure and continues.

C22 nevertheless states that the client owns the launch until it settles and that a late process is killed unwritten.

There is no defined owner after the one-second guard expires and the client finishes shutdown. The same issue arises if the process start future never resolves: its outstanding operation may prevent natural process termination, while forced termination removes the callback that was supposed to kill the eventual helper.

**Consequence:** The design promises both bounded shutdown and disposal of arbitrarily late processes without specifying how either promise survives the client's exit.

**Required resolution:** Define what remains guaranteed after the hang guard. Use an owned launch mechanism with a bounded cancellation contract or state the residual limitation accurately. Cover a start completing after the guard, not only before it.

#### M11. The grant proposal scenario does not distinguish an exact grant from a prefix grant

**References:** D9; `engine-rpc/spec.md:34-43`; `tool-permissions` → Prefix length and exact grants.

The RPC grant-answer scenario says that answering a prefix grant allows later calls of `dart test` with more words. The permission specification distinguishes two different cases:

- Granting the first two words of `dart test a.dart` creates a prefix.
- Granting the entire command `dart test` creates an exact grant and does not cover `dart test a.dart`.

The RPC example needs to make the granting argv and chosen word count explicit. The answer's word count alone is insufficient to determine its match mode.

**Consequence:** The RPC acceptance test can accidentally authorize a broader command family than the permission rules permit.

**Required resolution:** Use a three-word granting command and `prefix: 2` in the positive prefix scenario. Add the corresponding two-word exact-command case to the RPC-facing acceptance coverage.

#### M12. The prompt arming evidence needs a bounded frame-notification path

**References:** D3, D8, D19, C16; `terminal-client` → Arming evidence from the reader; Resource Bounds.

The main-isolate-to-reader direction is new. After every drawn frame the frame loop sends the reader its sequence number. The reader can be blocked waiting on a console handle, POSIX `poll`, or handoff credit.

The four-batch handoff bound applies in the other direction. The design gives no bound or coalescing rule for frame notifications, and neither reader wait explicitly includes a frame-notification wakeup.

Two outcomes are possible under the stated contract:

- Frame notifications accumulate while the user is idle and frames continue to change.
- The next keyboard acquisition uses an obsolete frame number because the reader has not processed the notification identifying the displayed prompt.

The latter fails closed, but can make an apparently armed prompt ignore a valid first answer.

**Consequence:** The arming mechanism introduces an unaccounted producer queue and can make input acceptance depend on isolate scheduling rather than the specified frame evidence.

**Required resolution:** Define a bounded latest-frame handoff and how the reader observes it before acquisition without delaying stop or input handling. Include a long idle period with frame activity followed by one answer, and a saturated input handoff.

#### M13. Several normative scenarios still lack observable acceptance conditions

**References:** `engine-rpc` → Status names its selection; `terminal-client` → Pending sends, Bounded work in a visible frame; D17, D18; Specwright review checklist.

The following scenarios do not yet establish the behavior their requirements promise:

- **Status from an exchange that ended after a switch:** “that status carries the counter value it was computed for” does not specify the counter or the controlled capture point. An incorrect status can report its own incorrect counter consistently.
- **Snapshot before the reply:** “it is delivered once” does not establish when the running exchange creates a step. Admission alone does not guarantee delivery under the new steering rules.
- **Combining marks in one cluster:** “the view fills over several frames” does not specify the visible geometry or amount of text needed to fill it. With the new marker rule, the viewport can legitimately fill during the first bounded slice.

These are deterministic behaviors suitable for automated tests, not user qualification.

**Consequence:** The eventual test map can contain assertions that either pass without checking the ordering defect or fail a correct bounded implementation.

**Required resolution:** Give the status scenario explicit captured selection and offset values. Supply a next-step commitment in the delivery scenario. Assert per-frame work and eventual progress independently of the number of frames required to fill a particular viewport.

#### M14. The carried constraints omit an authorization boundary and a cache-lifetime rule

**References:** D9, D13; C3, C13, C21, C24; Specwright schema → Carried constraints.

The new C19–C25 entries address the previously listed cross-component invariants. Two additional decisions need durable destinations:

- The distinction between a grant whose selected prefix equals the complete argv and a grant that permits longer argv. Removing that distinction changes `dart test` from an exact grant into a broader unattended authorization.
- The restriction that result demand comes only from the visible window and the declared lookahead, with obsolete queued reads removed. Generation checks alone do not prevent historical cards from flooding the read queue.

Both rules already have normative capability requirements. They need ledger entries pointing to those requirements, not additional mechanisms.

**Consequence:** A future refactor can preserve the current ledger while widening grants or reintroducing session-wide result fetching.

**Required resolution:** Add one carried constraint for each rule, with one destination each in the existing `tool-permissions` and `terminal-client` deltas.

### Suggestions

#### S1. Keep the experiment's existing renderer comparison

The shared `render` harness, fixture identities and production rerun remain appropriate. Include cache eviction in the production projection measurement so the benchmark also exercises repeated card navigation rather than only the initial folded and unfolded views.

#### S2. Use the existing writer queue as the serialization authority

The steering change already needs a writer-owned recovery path. Keeping the attachment and settlement sequencing there avoids introducing a second driver-level transaction mechanism. The individual journal records and their recovery behavior should remain visible.

#### S3. Preserve the external evidence boundary

G1–G4 and A1–A5 cover the stated external assumptions about nocterm startup, input ownership, rendering and component testing. No additional blocking finding rests solely on an unverifiable nocterm claim. Keep the gates as prerequisites and retain the stop-on-failure outcomes.

## Verdict

VERDICT: REVISE

The revisions address most of round 5. The remaining blockers concern serialization of steer settlement and revocation of outstanding grant decisions. Both affect durable or authorization-sensitive behavior. Neither requires changing S1–S8.

## Required Changes

Resolve C1 and C2 before generating `tasks.md`. Align the associated normative requirements and acceptance scenarios with their actual serialization boundaries. Address the remaining RPC, input, recovery, resource-ownership and carried-constraint findings in the revised artifacts.

CHANGES_APPLIED: n/a

## Rebuttals

### Round 5 disposition

| Previous finding | Status | Assessment |
|---|---|---|
| C1. Steer after loss of exchange ownership | **Still open** | Guarded refusal now explicitly drops affected steers, and recovery is defined. The proposed adjacency guarantee does not account for the existing asynchronous write gate. See C1. |
| C2. Granting record survives cancellation | **Resolved** | D9 gives the runtime ownership of reservations, handles abandoned stage outcomes and rewrites pending cancellation records. The remaining contradictory normative wording is M2. Rewind invalidation is a separate issue, C2. |
| M1. Contradictory status event | **Resolved** | The successful-switch scenario and D11 now consistently require full status in the reliable reply and no separate post-selection event. |
| M2. Executable invisible during approval | **Still open** | The canonical executable is now required in the dock and detail view, and the drawings reflect it. The canonical directory required alongside it is absent from the specified grant item. See M1. |
| M3. Answer editor budget | **Resolved** | The ordinary draft and answer buffer share the editing budget. Returned text goes to the ordinary draft. Both edge cases have scenarios. |
| M4. Prompt acquisition evidence | **Resolved** | The shared clock, frame sequence, first-byte stamp and overlay epoch are explicit. The newly introduced notification path needs its own bound and wakeup contract, M12. |
| M5. Premature dismissal | **Still open** | The normative dismissal point now requires user action. The state diagram still dismisses on restoration, and resync can present the same restored steer again. See M4. |
| M6. Clipboard launch during shutdown | **Still open** | The delayed-start case within the guard is specified. Ownership after the guard expires is not. See M10. |
| M7. Search overlap | **Resolved** | The 1 KiB UTF-8 query bound and overlap rule establish progress across bounded slices. |
| M8. Foreground rewrapping | **Resolved** | The foreground text budget, cluster cap, continuation markers and pathological G4 workload address the original unbounded input. One acceptance assertion needs refinement, M13. |
| M9. Folded-card read demand | **Resolved** | Visible-window demand, bounded lookahead, deduplication and obsolete queued-read removal are explicit. Derived-page retention is a separate issue, M7. |
| M10. Reliable-output threshold | **Still open** | Backpressure is correctly distinguished from a hard cap, and concurrent prompt and result producers are acknowledged. The complete reliable snapshot is still missing from the accounting. See M9. |
| M11. Compaction information | **Resolved** | `/context` exposes the full status, and compact status distinguishes unknown usage, estimated values and stopped policies. |
| M12. Admission durability | **Resolved** | The recovery scenarios distinguish an absent incomplete line from a complete surviving admission line before flush returns. |
| M13. Drawings, newline and denial | **Resolved** | Screen 5 identifies a two-chord qualification, screen 7 reserves a separate target row, and C16 distinguishes approval inspection from denial. |
| M14. Durable destinations | **Resolved** | C19–C25 cover the previously identified selection, resync, result, clipboard, diagnostics, reservation and settlement invariants. M14 identifies two additional rules. |
| S1. Common experiment harness | **Resolved** | D17 retains one harness and adds pathological workloads. |
| S2. Guarded refusal as a distinct outcome | **Resolved** | D12 and the capability delta distinguish stale refusal from broken storage. The separate ordering defect is C1. |
| S3. Nocterm evidence boundary | **Resolved** | The design retains explicit assumptions and measured gates. External package claims were not treated as independently verified. |

### Owner checkpoint review

This review covered the current design beyond the scoped repairs. The new authorization finding concerns what happens to an outstanding grant decision when rewind revokes its authority. The new steering finding concerns the interaction between the revised ordering guarantee and the repository's existing write gate.

The owner-selected fullscreen architecture, unmodified nocterm dependency, additive RPC v1, steering semantics, qualification terminals, engine-run grants, grant breadth and Windows newline choices remain unchanged. The outstanding findings concern their implementation contracts.

<!-- specwright-design-progress -->
<!-- eyJ2ZXJzaW9uIjoxLCJyb3VuZCI6Niwic2NvcGVfcm91bmQiOjYsImV4dGVuZGVkIjp0cnVlLCJsb2ciOlt7InJvdW5kIjoyLCJyZXBhaXJzIjoiQzEtQzggYW5kIE0xLU0xMyBhZGRyZXNzZWQ6IFZULW9ubHkgaW5wdXQgd2l0aCBtYXJrZXItb25seSBwYXN0ZTsgbm8gUG93ZXJTaGVsbCBncmFudHM7IGdyYW50cyBpbnN0YWxsZWQgb24gY29tbWl0IHdpdGggZGlyZWN0IGV4ZWM7IHN0ZWVyIGNvbW1pdCBwb2ludCBpbiB0aGUgc3RlcCByZWNvcmQgd2l0aCB3cml0ZXIgcmVjb3Zlcnk7IG1vZGVsIHN3aXRjaCBjaGVja3MgYW5kIHJlYXNvbmluZyBmaWx0ZXI7IHJlbGF5IHN0YXlzIGFsbG93L2Rlbnk7IHNhZmUgdGV4dCBhdCBldmVyeSB3cml0ZTsgcmVhZHktdG8tc3VibWl0IGNvbnRyYWN0OyByYXcgcmVhZExpbmVzOyBFc2Mgd2FpdDsgc2h1dGRvd24gb3JkZXI7IGJvdW5kcyBzcGxpdDsgaGlzdG9yeSBmaWxlIGRyb3BwZWQ7IGRyYXdpbmdzIGZpeGVkIn0seyJyb3VuZCI6MywicmVwYWlycyI6IlJvdW5kIDIgQzEtQzYsIE0xLU0xNSwgUzEtUzI6IHBlbmRpbmcgc2VuZHMgcmVzb2x2ZWQgb25seSBieSByZXBseSBwbHVzIG9uZSBpZGVtcG90ZW50IHJlY29uY2lsaWF0aW9uOyBtb2RlbCBzd2l0Y2ggb25seSB3aGlsZSBpZGxlLCByZWNoZWNrZWQgYXQgc3VibWl0LCBzZWxlY3Rpb24gY291bnRlciBvbiBzdGF0dXM7IHByb2dyYW0gaWRlbnRpdHkgY2hlY2tlZCBhdCBsYXVuY2ggYW5kIGdyYW50IHJlc2VydmF0aW9uIGJlZm9yZSB0aGUgcmVjb3JkOyBncmFudHMgY2xlYXJlZCBieSByZXdpbmQsIGNvdmVyZWQgcmVjb3JkcyBzdGF0ZSB0aGUgd2hvbGUgZ3JhbnQ7IHN0ZWVyIHJlY292ZXJ5IG1vdmVkIGludG8gdGhlIHdyaXRlciBvcGVuLCBtYXRjaGVkIGJ5IGV4Y2hhbmdlIGFuZCBpZCwgaGVsbG8uZHJvcHBlZF9zdGVlcnM7IE1PRElGSUVEIGRlbHRhcyBmb3Igc2Vzc2lvbi10cmVlLCBjb250ZXh0LWNvbXBhY3Rpb24sIGFnZW50LWxvb3A7IG9uZSA0IE1pQiBidWRnZXQgaW5jbC4gcGVuZGluZyB0ZXh0IHdpdGggc2VuZC1vcmRlciByZXN0b3JlOyBhbGxvd190ZXh0IHdpdGggY2hvaWNlcyBhbmQgYW5zd2VyIGVkaXRvcjsgZGV0ZXJtaW5pc3RpYyBzeW50YXgtb25seSBwcmVmaXggcnVsZSB3aXRoIGV4YWN0IGdyYW50czsgc3R5bGVkIHNhZmVSdW5zOyBtaW5pbXVtIHdpbmRvdyBhbmQgZG9jayBvdmVyZmxvdzsgYXJtaW5nIGZyb20gZmlyc3QgZHJhd24gZnJhbWU7IHJlc3VsdCB3aXJlLXNpemUgY2FwLCBpbnZhbGlkIHJhbmdlcywgb2ZmIHRoZSBjb21tYW5kIGxvb3AsIGdlbmVyYXRpb24gdGFnczsgZW5kLW9mLWV4Y2hhbmdlIHN0ZWVyIHJhY2Ugc2VyaWFsaXplZDsgc3RvcHBhYmxlIHJlYWRlciBhbmQgc2lnbmFsIHBhdGhzOyBwYXN0ZSBzdXBwb3J0IGJvdW5kYXJ5OyBzbGljZWQgcmV3cmFwIGFuZCBzZWFyY2g7IGJvdW5kZWQgY2xpcGJvYXJkOyBjaXRhdGlvbnMgZml4ZWQ7IGRyYXdpbmdzIGZpeGVkIn0seyJyb3VuZCI6MywiY2hvaWNlIjoic2NvcGVkLXBhc3MiLCJkZXRhaWwiOiJPd25lcidzIHN0YW5kaW5nIGluc3RydWN0aW9uIGluIHRoZSB0YXNrIGJyaWVmOiByb3VuZHMgbWF5IGdvIHBhc3QgdGhlIGxpbWl0IHdoaWxlIHRoZXkga2VlcCBmaW5kaW5nIHJlYWwgaXNzdWVzOyBzdG9wIGFuZCByZXBvcnQgYWZ0ZXIgc2l4IHJvdW5kcyBpZiBzdGlsbCBSRVZJU0UuIFJlcGFpcnMgc2NvcGVkIHRvIHJvdW5kIDMgZmluZGluZ3MgQzEtQzYsIE0xLU0xNSwgUzEtUzMuIn0seyJyb3VuZCI6NCwicmVwYWlycyI6IlJvdW5kIDMgQzEtQzYsIE0xLU0xNSwgUzEtUzM6IGNhbm9uaWNhbCBwcm9ncmFtIGFuZCBkaXJlY3RvcnkgaWRlbnRpdHkgY2hlY2tlZCByaWdodCBiZWZvcmUgbGF1bmNoLCByYWNlIGJvdW5kYXJ5IHN0YXRlZDsgcmV0dXJuZWQgdGV4dCBvbmx5IHRvIHRoZSBkcmFmdCwgcXVldWUgYWxvbmUgYXV0by1zZW50OyByZWFzb25pbmcgb2YgYW5vdGhlciBtb2RlbCBsZWZ0IG91dCByZWdhcmRsZXNzIG9mIG90aGVyIGxpbmVhZ2UgY2hhbmdlczsgZHJvcHBlZCBzdGVlcnMgbGlzdGVkIGZyb20gdGhlIHRyZWUgdW50aWwgYSBuZXcgZGlzbWlzcyBjb21tYW5kLCBBbHQrVSByZXN0b3JlIG92ZXJsYXksIG5vIGhlbGxvIGZpZWxkOyByZXN0b3JlIHBlciBzdGVlciB3aXRoaW4gdGhlIDQgTWlCIGJ1ZGdldDsgcmVzZXJ2YXRpb25zIHdpdGggb25lIG91dGNvbWUgZWFjaCwgZW5kIGRlY2lzaW9uIHdhaXRzIG9uIHJlc2VydmF0aW9uczsgcXVvdGUgZmxhZ3MgZnJvbSB0aGUgcHJvb2YgcGFyc2U7IG1hdGNoIG1vZGUgYW5kIGZ1bGwgZ3JhbnQgaW4gcmVjb3Jkczsgb25lIGRvY2sgcm93IGFsbG9jYXRpb247IGVuZ2luZS1zaWRlIHJlYWQgbGltaXQsIHN0cmVhbWluZyBsaW5lIGRlY29kZSwgc2h1dGRvd24gY2FuY2VsOyBjbGlwYm9hcmQgZGVhZGxpbmUgZnJvbSBzdGFydDsgZW5naW5lIHN0ZGVyciByaW5nOyBzdGF0dXMgb3JkZXJlZCBieSBzZWxlY3Rpb24gYW5kIG9mZnNldDsgQ3RybCtDIGJ5IGxheWVyOyByZWFkZXIgaXNvbGF0ZXMgb3duIGxvbmUtRXNjIHRpbWluZzsgbmV3bGluZSBnYXRlIHBlciBvd25lciBjaG9pY2U7IHNlbnNvcml1bSBjYXAgcmVjb3JkZWQgcGVyIHN0ZXA7IHRleHQtYm91bmRlZCBzbGljZXM7IGNpdGF0aW9ucyBhbmQgY29uc3RyYWludHMgQzEyLUMxNDsgY29tYmluZWQgNjB4MTIgZHJhd2luZyJ9LHsicm91bmQiOjQsImNob2ljZSI6InNjb3BlZC1wYXNzIiwiZGV0YWlsIjoiT3duZXIncyBzdGFuZGluZyBpbnN0cnVjdGlvbiBpbiB0aGUgdGFzayBicmllZjogcmV2aWV3IHJvdW5kcyBtYXkgZ28gcGFzdCB0aGUgbGltaXQgd2hpbGUgdGhleSBrZWVwIGZpbmRpbmcgcmVhbCBpc3N1ZXM7IGlmIHN0aWxsIFJFVklTRSBhZnRlciBzaXggcm91bmRzLCBjb21taXQgYW5kIHJlcG9ydC4gUm91bmQgNCBmaW5kaW5ncyBDMS1DNCwgTTEtTTEyIHdlcmUgYWxsIHJlYWwgYW5kIGFyZSByZXBhaXJlZDsgdGhlIHJldmlld2VyJ3MgY292ZXJhZ2Ugc3RheXMgdGhlIGZ1bGwgZGVzaWduLiJ9LHsicm91bmQiOjUsInJlcGFpcnMiOiJSb3VuZCA0IEMxLUM0LCBNMS1NMTIsIFMxOiBncmFudGluZyBiYXNoIGNhbGwgYm91bmQgdG8gdGhlIHByb2dyYW0gYW5kIGRpcmVjdG9yeSBzaG93biBhbmQgcnVuIHRocm91Z2ggdGhlIHNhbWUgY2hlY2tlZCBkaXJlY3Qgc3RhcnQ7IGZhaWxlZCBzdGVlciBhZG1pc3Npb24gYXBwZW5kIGJyZWFrcyB0aGUgd3JpdGVyIGFuZCBzdG9wcyB0aGUgZW5naW5lLCByZWNvdmVyeSBjb3ZlcnMgYm90aCBkdXJhYmxlIHByZWZpeGVzOyBBbHQrTSBhdG9taWNhbGx5IHRyYW5zZmVycyBxdWV1ZSBhbmQgZHJhZnQsIHJlZnVzYWwgcmV0dXJucyB0aGUgd2hvbGUgcGF5bG9hZDsgcmVhZGVyIGhvbGRzIGEgdHJhaWxpbmcgRVNDIGFuZCBkb2VzIG5vdCBydW4gdGhlIEVzYyBjbG9jayB3aGlsZSBvdXQgb2YgaGFuZG9mZiBjcmVkaXQ7IGtub3duIHN0ZWVyIGlkcyBhbnN3ZXJlZCBiZWZvcmUgZXhjaGFuZ2UgY2hlY2tzOyBuZXdsaW5lIGhpbnQgZnJvbSBhIHBlci10ZXJtaW5hbCBxdWFsaWZpY2F0aW9uIHRhYmxlOyBlc2NhcGVkIHdvcmRzIHN0YXkgcmVqZWN0ZWQgYnkgdGhlIHByb29mOyBlbmNvZGVkLXNpemUgY2hlY2sgYmVmb3JlIGF1dG8gc3VibWl0IGFuZCBBbHQrTTsgc2VsZWN0IHJlcGx5IGNhcnJpZXMgdGhlIHN0YXR1cyBhbmQgcmFpc2VzIHRoZSBmbG9vcjsgZ3JhbnRzIGFmdGVyIHlvbG8gYW5kIHNlcGFyYXRlIGZyb20gY29uZmlnIHJ1bGVzOyB0YWJzIGFzIG1hcmtlcnMgaW4gc2luZ2xlLWxpbmUgdGV4dDsgdHdvLXBhc3Mgcm93IGFsbG9jYXRpb24gYW5kIGNvcnJlY3RlZCBkcmF3aW5nczsgcmV3cmFwIGFuZCBzZWFyY2ggcmVzdW1hYmxlIGluc2lkZSBsb25nIGxpbmVzIHdpdGggYSA0IE1pQiBzaW5nbGUtbGluZSB3b3JrbG9hZDsgbGF0ZSBjbGlwYm9hcmQgc3RhcnQgb3duZWQgYW5kIGtpbGxlZDsgZXhpdCBwcmludG91dCBsaXN0cyB1bnNlbnQgYW5kIHVua25vd24tZGVsaXZlcnkgdGV4dDsgY29uc3RyYWludHMgQzE1LUMxOCwgY29udHJvbGxlZC1vcmRlcmluZyByZXN1bHQgc2NlbmFyaW9zLCByZWFsIHBhcnRpYWwtcmVzdG9yZSBzY2VuYXJpbywgcGF5bG9hZCBzaXplcyBmaXhlZCJ9LHsicm91bmQiOjUsImNob2ljZSI6InNjb3BlZC1wYXNzIiwiZGV0YWlsIjoiT3duZXIncyBzdGFuZGluZyBpbnN0cnVjdGlvbiBpbiB0aGUgdGFzayBicmllZjogcmV2aWV3IHJvdW5kcyBtYXkgZ28gcGFzdCB0aGUgbGltaXQgd2hpbGUgdGhleSBrZWVwIGZpbmRpbmcgcmVhbCBpc3N1ZXM7IGlmIHN0aWxsIFJFVklTRSBhZnRlciBzaXggcm91bmRzLCBjb21taXQgYW5kIHJlcG9ydC4gUm91bmQgNSBmaW5kaW5ncyBDMS1DMiwgTTEtTTE0IHdlcmUgYWxsIHJlYWwgYW5kIGFyZSByZXBhaXJlZDsgdGhlIHJldmlld2VyJ3MgY292ZXJhZ2Ugc3RheXMgdGhlIGZ1bGwgZGVzaWduLiJ9LHsicm91bmQiOjYsInJlcGFpcnMiOiJSb3VuZCA1IEMxLUMyLCBNMS1NMTQ6IHN0ZWVyIHNldHRsZW1lbnQgZGVjaWRlZCBhdCB0aGUgd3JpdGVyIHF1ZXVlIGhlYWQgcmlnaHQgYmVoaW5kIHRoZSBndWFyZGVkIHN0ZXAgcmVjb3JkLCBzdGFsZSBleGNoYW5nZSBkcm9wcyBpdHMgc3RlZXJzIGluIHRoZSBzYW1lIHJ1bjsgb25lIG93bmVyIGZvciBhIGdyYW50IHJlc2VydmF0aW9uLCBncmFudGluZyBkZWNpc2lvbiByZWFjaGVzIHRoZSBqb3VybmFsIG9ubHkgaW4gdGhlIHJ1bm5pbmcgcmVjb3JkLCBjYW5jZWxsZWQgY2FsbHMgcmVjb3JkIHNjb3BlIG5vbmU7IHNlbGVjdCByZXBseSBhbG9uZSBjYXJyaWVzIHRoZSBzdGF0dXM7IGNhbm9uaWNhbCBwcm9ncmFtIGFuZCBkaXJlY3Rvcnkgc2hvd24gZm9yIHNlc3Npb24gZ3JhbnRzOyBhbnN3ZXIgYnVmZmVyIHNlcGFyYXRlIGFuZCBjb3VudGVkLCByZXR1cm5lZCB0ZXh0IHRvIHRoZSBzZXQtYXNpZGUgZHJhZnQ7IGFybWluZyBldmlkZW5jZSBzdGFtcGVkIGJ5IHRoZSByZWFkZXIgd2l0aCBmcmFtZSBzZXF1ZW5jZSBhbmQgYWNxdWlzaXRpb24gdGltZSwgbmV3IGVwb2NoIHBlciBvdmVybGF5OyBkaXNtaXNzIG9ubHkgYWZ0ZXIgdXNlciBhY3Rpb247IGNsaXBib2FyZCBzdGFydCBvd25lZCBhdCBzaHV0ZG93bjsgc2VhcmNoIHF1ZXJ5IGNhcHBlZCBhdCAxIEtpQiB3aXRoIGd1YXJhbnRlZWQgcHJvZ3Jlc3M7IGdyYXBoZW1lIGNhcCBhbmQgcGVyLWZyYW1lIHZpc2libGUgd29yayBsaW1pdCB3aXRoIGEgY29tYmluaW5nLW1hcmsgd29ya2xvYWQ7IGNhcmQgcmVhZHMgbGltaXRlZCB0byB0aGUgdmlldyBhbmQgb25lIHdpbmRvdyBlaXRoZXIgc2lkZSwgZGVkdXBsaWNhdGVkOyBwdW1wIHRocmVzaG9sZCBkZXNjcmliZWQgYXMgYmFja3ByZXNzdXJlIHdpdGggcHJvZHVjZXIgYWNjb3VudGluZzsgL2NvbnRleHQgb3ZlcmxheSBmb3IgZnVsbCBjb21wYWN0aW9uIHN0YXR1czsgcmVjb3Zlcnkgc2NlbmFyaW9zIGJ5IGR1cmFibGUgcHJlZml4OyBkcmF3aW5ncyBhbmQgQzE2IHNwbGl0IGFsbG93IGZyb20gZGVueTsgY29uc3RyYWludHMgQzE5LUMyNSJ9XX0= -->

## Review progress

- Validated round: 6 (scope round 6)
- Repairs before round 2: "C1-C8 and M1-M13 addressed: VT-only input with marker-only paste; no PowerShell grants; grants installed on commit with direct exec; steer commit point in the step record with writer recovery; model switch checks and reasoning filter; relay stays allow/deny; safe text at every write; ready-to-submit contract; raw readLines; Esc wait; shutdown order; bounds split; history file dropped; drawings fixed"
- Repairs before round 3: "Round 2 C1-C6, M1-M15, S1-S2: pending sends resolved only by reply plus one idempotent reconciliation; model switch only while idle, rechecked at submit, selection counter on status; program identity checked at launch and grant reservation before the record; grants cleared by rewind, covered records state the whole grant; steer recovery moved into the writer open, matched by exchange and id, hello.dropped_steers; MODIFIED deltas for session-tree, context-compaction, agent-loop; one 4 MiB budget incl. pending text with send-order restore; allow_text with choices and answer editor; deterministic syntax-only prefix rule with exact grants; styled safeRuns; minimum window and dock overflow; arming from first drawn frame; result wire-size cap, invalid ranges, off the command loop, generation tags; end-of-exchange steer race serialized; stoppable reader and signal paths; paste support boundary; sliced rewrap and search; bounded clipboard; citations fixed; drawings fixed"
- Owner round 3: `scoped-pass` — "Owner's standing instruction in the task brief: rounds may go past the limit while they keep finding real issues; stop and report after six rounds if still REVISE. Repairs scoped to round 3 findings C1-C6, M1-M15, S1-S3."
- Repairs before round 4: "Round 3 C1-C6, M1-M15, S1-S3: canonical program and directory identity checked right before launch, race boundary stated; returned text only to the draft, queue alone auto-sent; reasoning of another model left out regardless of other lineage changes; dropped steers listed from the tree until a new dismiss command, Alt+U restore overlay, no hello field; restore per steer within the 4 MiB budget; reservations with one outcome each, end decision waits on reservations; quote flags from the proof parse; match mode and full grant in records; one dock row allocation; engine-side read limit, streaming line decode, shutdown cancel; clipboard deadline from start; engine stderr ring; status ordered by selection and offset; Ctrl+C by layer; reader isolates own lone-Esc timing; newline gate per owner choice; sensorium cap recorded per step; text-bounded slices; citations and constraints C12-C14; combined 60x12 drawing"
- Owner round 4: `scoped-pass` — "Owner's standing instruction in the task brief: review rounds may go past the limit while they keep finding real issues; if still REVISE after six rounds, commit and report. Round 4 findings C1-C4, M1-M12 were all real and are repaired; the reviewer's coverage stays the full design."
- Repairs before round 5: "Round 4 C1-C4, M1-M12, S1: granting bash call bound to the program and directory shown and run through the same checked direct start; failed steer admission append breaks the writer and stops the engine, recovery covers both durable prefixes; Alt+M atomically transfers queue and draft, refusal returns the whole payload; reader holds a trailing ESC and does not run the Esc clock while out of handoff credit; known steer ids answered before exchange checks; newline hint from a per-terminal qualification table; escaped words stay rejected by the proof; encoded-size check before auto submit and Alt+M; select reply carries the status and raises the floor; grants after yolo and separate from config rules; tabs as markers in single-line text; two-pass row allocation and corrected drawings; rewrap and search resumable inside long lines with a 4 MiB single-line workload; late clipboard start owned and killed; exit printout lists unsent and unknown-delivery text; constraints C15-C18, controlled-ordering result scenarios, real partial-restore scenario, payload sizes fixed"
- Owner round 5: `scoped-pass` — "Owner's standing instruction in the task brief: review rounds may go past the limit while they keep finding real issues; if still REVISE after six rounds, commit and report. Round 5 findings C1-C2, M1-M14 were all real and are repaired; the reviewer's coverage stays the full design."
- Repairs before round 6: "Round 5 C1-C2, M1-M14: steer settlement decided at the writer queue head right behind the guarded step record, stale exchange drops its steers in the same run; one owner for a grant reservation, granting decision reaches the journal only in the running record, cancelled calls record scope none; select reply alone carries the status; canonical program and directory shown for session grants; answer buffer separate and counted, returned text to the set-aside draft; arming evidence stamped by the reader with frame sequence and acquisition time, new epoch per overlay; dismiss only after user action; clipboard start owned at shutdown; search query capped at 1 KiB with guaranteed progress; grapheme cap and per-frame visible work limit with a combining-mark workload; card reads limited to the view and one window either side, deduplicated; pump threshold described as backpressure with producer accounting; /context overlay for full compaction status; recovery scenarios by durable prefix; drawings and C16 split allow from deny; constraints C19-C25"
