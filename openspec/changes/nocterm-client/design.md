# Design

## Triage

| Trigger | Applies? | Evidence |
|---|---|---|
| T1 Components (new component, or 3+ with directed relationships) | yes | New terminal backend, input decoder, client model, views and experiment harness, plus engine changes in the writer, gate, shell tool, driver, request builder, result reader and RPC server |
| T2 State (persistent state, caches, 3+ state machine) | yes | Steer request states and step steer lists; session grants; client queue, pending-send, prompt and scroll state machines; per-block height cache and result-page cache |
| T3 Concurrency (background work, workers/isolates, async, retries) | yes | Windows console reader isolate; steers arriving while steps and calls run; `select` racing exchange admission; streaming deltas racing commits; queued submit racing the exchange end |
| T4 Boundaries (data format, migration, shared interface, IPC, external) | yes | RPC v1 additions (`select`, `steer`, `result`, prompt `choices` and `grant`, `hello` fields); new fields on step records (`steers`, the sensorium cap); the `dismiss` command; nocterm as an external dependency; terminal escape protocols |
| T5 Volume (grows without a fixed bound) | yes | Transcript size (the 5k-line budget), paste and draft size, queued steers, session grants, result pages, exit printout |
| T6 Risk (security, money, data loss, unrecoverable user data) | yes | Session grants widen what runs without a prompt; untrusted text written to a terminal; paste and clipboard handling |

TIER: FULL

## Context

The proposal covers the motivation and the owner decisions. This section lists only the current facts the approach depends on.

**Engine and RPC.**
- RPC v1 parses exactly four commands: `submit`, `interrupt`, `answer` and `status`. Any other `type` is `unknown command` (`lib/src/rpc/protocol.dart:99-128`). An input line is at most 1 MiB (`lib/src/rpc/protocol.dart:11`).
- `hello` carries the protocol, session, workspace, model and resume counts, and no effort (`lib/src/rpc/protocol.dart:151-172`).
- `answer` is passed straight to the prompt channel (`lib/src/rpc/server.dart:340-345`). The channel accepts only one of the `choices` the opener passed (`lib/src/tools/ask.dart:108`, `lib/src/tools/ask.dart:137-139`). A prompt item serializes `key`, `kind`, `tool`, `input` and `agent`, but not its choices (`lib/src/tools/ask.dart:48-54`).
- The permission gate's order is credential refusal, built-in rules, user rules, yolo, then the prompt (`lib/src/permissions/gate.dart:86-107`). The prompt is opened with the fixed choices `allow` and `deny`; an `allow` whose target moved while the prompt was open is refused, and the allow record carries the target and, for an edit, the `sha256` of the bytes shown (`lib/src/permissions/gate.dart:307-342`).
- User `bash` rules match an argv prefix only on a POSIX shell, and only when the program resolves outside the workspace (`lib/src/permissions/gate.dart:182-196`). `tokenizeSimple` returns null for separators, redirection, grouping, expansion, comments, escapes, globs and leading assignments (`lib/src/shell/proof.dart:33-48`).
- The shell tool starts a command directly, without a shell, only when its permission record says `by: builtin` or `by: user`; a user-rule call runs its `tokenizeSimple` argv (`lib/src/tools/bash.dart:143-165`).
- A relayed child permission prompt is reopened in the parent with the choices `allow` and `deny`; questions keep their choices and free-text flag (`lib/src/tools/agent.dart:276-298`).
- The writer admits a request with one `set` of fingerprint, state and turn (`lib/src/session/writer.dart:591-625`). Settling a request that is not `admitted` fails (`lib/src/session/writer.dart:758-790`). On open for writing, it settles every admitted request as `interrupted` with reason `effect-uncertain` (`lib/src/session/writer.dart:792-803`).
- `submit` refuses while an exchange runs (`SubmitBusy`) and refuses a stale turn (`lib/src/loop/driver.dart:518-520`). The running flag clears in a `whenComplete` after the exchange returns (`lib/src/loop/driver.dart:541-545`), and the exchange returns after its end record and its request completion (`lib/src/loop/driver.dart:591-607`).
- `interrupt` cancels the exchange token and the live calls (`lib/src/loop/driver.dart:426-432`). Resume finalizes running steps and exchanges (`lib/src/loop/driver.dart:449-471`). The step loop ends at `maxSteps` (`lib/src/loop/driver.dart:585-588`).
- A step is created by one `set` record holding its exchange, model, effort, lineage and compaction policy, before its request is built (`lib/src/loop/driver.dart:737-760`). A later merge records the exact sensorium block admitted (`lib/src/loop/driver.dart:856-877`).
- Request lineage includes the provider, route and model (`lib/src/loop/request_builder.dart:240-245`). The continuity check runs only from a selected compaction boundary on: `inSuffix` starts false and turns true at the cut step, so with no boundary nothing is checked (`lib/src/loop/request_builder.dart:572-589`), and projection forwards every opaque reasoning and compaction item unchanged (`lib/src/loop/request_builder.dart:650-664`). From a boundary on, an opaque item under another lineage is refused with `incompatible continuity`. History projection skips steps that are not `completed` and adds the exchange prompt as a user message (`lib/src/loop/request_builder.dart:593-612`).
- Effort is a constructor-time `final` in the driver (`lib/src/loop/driver.dart:215-216`), the request builder (`lib/src/loop/request_builder.dart:191-192`), the tool runtime (`lib/src/tools/runtime.dart:396`) and the tool context (`lib/src/tools/tool.dart:170`). The child launch writes the context's effort into the child's argv (`lib/src/tools/agent.dart:55-76`), and the child's startup reads it (`lib/src/cli/rpc_command.dart:177-186`).
- With no `--model` and no configured model, startup uses the model of the session's last step (`lib/src/cli/rpc_command.dart:396`, `lib/src/cli/rpc_command.dart:416`).
- `startDirect` resolves the program again at launch, through an absolute `PATH` entry outside the workspace, and checks nothing against an earlier resolution (`lib/src/shell/direct_exec.dart:108-134`).
- A question's free-text flag `allow_text` is independent of its choices (`lib/src/tools/ask.dart:174-175`, `lib/src/tools/ask.dart:203-213`), and the child relay keeps it (`lib/src/tools/agent.dart:297`). The prompt item does not carry it today (`lib/src/tools/ask.dart:48-54`).
- A snapshot carries the whole tree, `meta/requests` included, captured at one offset before its compaction status is awaited (`lib/src/rpc/server.dart:235-249`). Replies and prompts are reliable events. `update` and `stream` are droppable (`lib/src/rpc/pump.dart:50-57`), and so is the `compaction_status` sent at an exchange end (`lib/src/rpc/server.dart:276-297`). `status {id}` answers from `meta/requests` (`lib/src/rpc/server.dart:398-405`).
- RPC startup opens the writer, whose open settles admitted requests, and attaches the tool runtime, which finalizes calls and jobs, before the driver exists (`lib/src/cli/rpc_command.dart:196-261`).
- The snapshot carries compaction status, and a `compaction_status` event follows each exchange end (`lib/src/rpc/server.dart:235-248`, `lib/src/rpc/server.dart:276-297`). A rewind is followed by `resync` and a snapshot (`lib/src/rpc/server.dart:301`).
- Stored results page through `readMore`, which returns a composed, model-facing text of at most 400 lines (`lib/src/results/reader.dart:10-43`).

**Line client.** `lib/src/client/` already has the pieces the fullscreen client reuses:
- the tree mirror (`lib/src/client/mirror.dart:9-50`)
- the prompt queue, with one active prompt and at most one answer in flight (`lib/src/client/prompt_state.dart:56-108`)
- the engine process link (`lib/src/client/engine_process.dart:11-28`)
- two text-escaping helpers that are not equivalent (`lib/src/client/render.dart:36-73`): `modelText` keeps tabs and line feeds and does not escape lone surrogates or tell a literal `\u{1B}` apart from its own escape; `exactLines` handles those cases differently. D21 replaces both with one styled form for the fullscreen client.

**nocterm 0.9.0** (pub cache, MIT, no advisories on 2026-12-19; outside this repository, so these are recorded observations, each covered by a week-one gate):
- `runApp` wraps the app in `DebugOverlay` and, in a non-product build, starts a loopback HTTP log server and writes its port to a file under the user's home (`lib/src/binding/run_app_io.dart`, `lib/src/utils/log_server.dart`). Gate G3.
- `TerminalBinding` and `TerminalBackend` are exported. The backend supplies an input byte stream, size, resize and shutdown streams, raw mode and exit (`lib/src/backend/terminal_backend.dart`). Gate G3.
- The binding parses the backend's bytes itself, turns every paste into a clipboard copy plus a synthetic Ctrl+V, and toggles debug mode on Ctrl+G (`lib/src/binding/terminal_binding.dart`). D2 keeps all bytes away from it.

## Decisions

### D1: Start nocterm's binding directly, never `runApp`

- **Choice:** The client builds nocterm's `TerminalBinding` over `KehaiBackend`, attaches the root component and runs the frame loop itself, without `DebugOverlay`, the log server or hot reload. Gate G3 checks that this works with the exported API.
- **Rejected:** `runApp(app, backend: …)`. In a development build it opens a loopback HTTP server and writes a port file to the user's home, which a coding agent's client must not do unannounced. Its debug overlay takes a chord.
- **Reversal cost:** low
- **Important:** yes, weak evidence (G3 settles it)
- **Chosen by:** agent

### D2: Kehai owns all keyboard, paste and mouse input

- **Choice:** `KehaiBackend.inputStream` gives nocterm an empty stream that never ends. Kehai's reader decodes all input into Kehai events (key with modifiers, paste, paste-too-large, mouse, focus). A Kehai router dispatches them to named actions for the top layer. nocterm only lays out, paints, diffs and writes frames. Its focus, `TextField`, clipboard and key handling are not used.
- **Rejected:**
  - Feeding re-encoded bytes into nocterm's parser and using its `TextField`. Every paste would still become a clipboard copy plus Ctrl+V, and Ctrl+G would still reach the debug toggle.
  - Patching nocterm. The owner ruled that out.
- **Reversal cost:** medium
- **Important:** yes, it binds future changes (the client's input contract)
- **Chosen by:** user (S2), with the detail chosen by agent

### D3: One VT input path; paste boundaries only from bracketed paste markers

- **Choice:** Every terminal is read as VT input.
  - On Windows the console is set to `ENABLE_VIRTUAL_TERMINAL_INPUT`, with win32-input-mode (`CSI ? 9001 h`) and bracketed paste requested. A reader isolate waits on the console input handle and a stop event together, then reads up to 512 records with `ReadConsoleInputW`, and passes the characters they carry to the decoder.
  - **Acquisition owns timing.** On both platforms the reader runs in its own isolate, so client work on the main isolate never delays reading. The reader sends the decoder an ordered stream of tokens: byte batches and `esc-timeout`. **A trailing ESC stays in the reader.** When acquired input ends in ESC, the reader sends the bytes before it and holds the ESC back. It sends the held ESC only together with the bytes acquired after it, or, once it has waited on input for 50 ms on its injected clock with nothing acquired, as `esc-timeout`. The 50 ms counts only time spent waiting on input with the ESC held, never time spent waiting for handoff credit (D19): when credit is exhausted the reader neither reads nor runs the clock, and when credit returns it reads what the terminal has already delivered before it starts the wait. So a continuation that arrived while the client was busy is always acquired before any timeout. The decoder has no timer. Rendering, model backlog or a full handoff therefore delays decoding but cannot turn an `ESC [200~` the terminal delivered in time into an Esc key. The one ambiguity left is a terminal or link that delivers the ESC and the rest of a sequence more than 50 ms apart; that input decodes as Esc followed by typed text, and the support boundary below covers it.
  - The decoder recognises win32-input-mode sequences (which carry Shift, Alt and Ctrl for every key, Return included), the kitty keyboard protocol, modifyOtherKeys, legacy sequences, bracketed paste and SGR mouse.
  - A paste is recognised only between `ESC[200~` and `ESC[201~`, never from timing or read batches. A qualified terminal that does not send the markers fails gate G1 and goes to the owner.
  - **Support boundary.** The guarantee that a paste never submits holds for input that carries the markers, and is qualified on the three named terminals. On any other terminal that sends no markers, a paste arrives as typed keys, and a pasted Return submits as a typed one would. The client cannot detect missing support before a paste, so it does not claim it: `/help` and the README name the qualified terminals.
  - Ctrl+J is decoded as the newline action. Whether a terminal sends CR or LF for Enter, and Ctrl+J as LF, is recorded per terminal by G2 rather than assumed.
  - **Shown newline keys follow what was qualified.** G2 records, per qualified terminal, which of Shift+Enter and Ctrl+J arrive as a newline. The result is a table in the client, keyed by the terminal it identifies at start: Windows Terminal by `WT_SESSION`, GNOME Terminal by `VTE_VERSION`, and conhost as a Windows console with neither. The composer hint, `/help` and the key map name exactly the keys qualified for that terminal: `Shift+Enter or Ctrl+J`, `Shift+Enter`, or `Ctrl+J`. On a terminal it cannot identify, the hint names `Ctrl+J`, and adds `Shift+Enter` only after a Shift+Enter has actually arrived as a newline in this run. A report form that could carry Shift is not taken as evidence that the terminal forwards it.
- **Rejected:**
  - A Windows record mode that takes modifiers from `dwControlKeyState` and treats a batch with characters and a Return as a paste. A read batch is not a paste boundary: a paste spread over two batches can submit its first part, and typed keys can merge into a paste.
  - An environment override selecting another input path, which could select a path that is not paste-safe.
- **Reversal cost:** low
- **Important:** yes, weak evidence (A1; G1 and G2 settle it)
- **Chosen by:** agent

### D4: POSIX input reads raw standard input

- **Choice:** On Linux the backend puts standard input in raw mode (no echo, no line mode). A reader isolate waits with `poll` on file descriptor 0 and a stop pipe, reads what is available with `read`, both through `dart:ffi` on libc, and sends the same token stream as the Windows reader (D3). Resize comes from `SIGWINCH`. `SIGINT` maps to the Ctrl+C action, so Ctrl+C works whether or not the terminal sends 0x03 (assumption A2).
- **Rejected:**
  - nocterm's `StdioBackend`, whose bytes would again go through nocterm's parser.
  - Subscribing to `stdin` on the main isolate. Its data events and a lone-Esc timer are both delayed by main-isolate work, and their order after a stall is not defined, so a paste marker could be cut (D3).
- **Reversal cost:** low
- **Important:** no
- **Chosen by:** agent

### D5: A pure client model drives thin views

- **Choice:** `ClientModel` holds the tree mirror and transcript projection, the draft, queue, pending sends, prompt state, overlay stack, scroll, search and selection, and the status inputs. Work that is not viewport-sized runs in slices bounded by text, not by blocks: a slice handles at most 256 KiB of block text, and a larger block is processed in parts that resume at a character offset, inside a physical line when the line is longer than a slice. A resumed wrap carries its column and the grapheme cluster it stopped before, so a slice boundary never changes the wrapping. A grapheme cluster is capped at 32 code points; each code point past the cap starts its own cluster and, when it has no width, is drawn as a marker, so segmentation always advances.
  - **Rewrap.** After a width change the visible rows are wrapped first, then the rest a slice per frame. Visible work is bounded too: for a block larger than a slice, the frame wraps forward from the block and character offset the view is anchored at until the window is full or it has processed 256 KiB of text, whichever is first, and the rest of that block waits for its slices. Rows not reached in a frame show `…` and are filled in by the next frames. Each pass carries the width it was started for; a newer width cancels it, and results for an old width are discarded, never cached. Until a block is wrapped at the current width, its height is estimated from its character count, and the scroll position stays anchored to a block and an offset inside it, so the estimate moves the scroll bar, not the view.
  - **Search.** A search scans a slice per frame and resumes inside a large block, or inside a long line. Queries are limited to 1 KiB of UTF-8; a longer one is refused with `search text too long (limit 1 KiB)`. Each slice after the first starts at most the query's byte length minus one before where the last one ended, on a character boundary, so a match that crosses a slice boundary is found once and every slice advances by at least 255 KiB. A new query or a closed search cancels the old scan. It changes only through `dispatch(action)`, which returns effects: RPC commands, clipboard writes and exit. Views are nocterm components that read model snapshots. A clock is injected for the arming delay, the lone-Esc wait and elapsed times. Key chords map to named actions per layer (overlay, prompt, composer) in one table, which `/help` prints and gate G2 checks in full.
- **Rejected:** State held in nocterm `StatefulComponent`s, as a widget app would do. Behaviour would only be testable through rendering, and the same chord could mean different things in different widgets.
- **Reversal cost:** medium
- **Important:** no
- **Chosen by:** agent

### D6: Transcript rendering: lazy list first, one-pass render object if the budget is missed

- **Choice:** The transcript is a list of blocks: exchange prompt, steer, step text, call card and usage footer, keyed by tree path. It is rendered with nocterm's lazy `ListView.builder` and a height cache keyed by (block key, block revision, width). A block's wrapped lines are cached per width, and a long block paints only its visible line range. A delta or update marks one block dirty. If G4 misses its budget, a `TranscriptRenderObject` inside nocterm paints only the visible rows from cached wrapped lines, and nocterm keeps the dock and overlays. G3 includes a minimal render-object probe, so the fallback's feasibility is known before G4. If the fallback also misses, the change stops for an owner decision.
- **Rejected:** Writing the one-pass render object first. The architecture asks for the measurement before that cost (`openspec/architecture.md`, "Resource bounds and failure visibility").
- **Reversal cost:** medium
- **Important:** yes, weak evidence (G4 settles it)
- **Chosen by:** agent

### D7: Synchronized output only if measured tearing needs it

- **Choice:** `KehaiBackend.writeRaw` can wrap each frame write in DEC 2026 begin and end. It is off by default, and turned on for a terminal only where the experiment saw tearing and the terminal answers the DECRQM query for mode 2026.
- **Rejected:** Always wrapping. conhost may print unknown private modes as text (assumption A3).
- **Reversal cost:** low
- **Important:** no
- **Chosen by:** agent

### D8: The approval prompt lives in the dock

- **Choice:**
  - The active prompt shows in the dock with its kind, tool, resolved target, preview lines and the engine's `choices`, plus a prefix editor for a `bash` prefix grant.
  - **Arming.** The 300 ms delay starts at the first frame that drew the prompt, as reported by the frame loop, not when the prompt became active in the model. Acquisition carries the evidence: after each frame is written, the frame loop sends the reader isolate the frame's sequence number, and the reader stamps every batch with the last sequence it had received before the read and the acquisition time. Both isolates read one monotonic clock, injected as one controllable source in tests. A key takes the stamp of the batch holding its first byte, so a sequence split across reads counts from when it began. Enter, digits and Esc count for a prompt only when their stamp names a frame at or after the prompt's first drawn frame in the current arming epoch and their acquisition time is at least 300 ms after that frame. A frame the reader has not yet heard of only makes the stamp older, so delay errs towards ignoring a key. Opening an overlay over the prompt starts a new epoch, and the prompt's first frame in it starts the delay again. A prompt that becomes active after waiting behind another starts its own delay at its own first frame. Arrows always work.
  - **Layout at the minimum size.** The minimum supported window is 60×12; below it the client draws only `window too small (60×12 minimum)` and the status line, and answers nothing from keys other than Ctrl+C and the resize.
  - **Row allocation.** One function gives out the window's rows in two passes. First it reserves every mandatory row:
    1. status line, 1 row
    2. working row, 1 row while a turn runs
    3. composer, 1 row
    4. transcript, 2 rows
    5. while a prompt is open: its title, 1 row; its choices, 1 row; one queue row (`N queued`) when anything is queued; and its target, 1 row

    Then it gives out the rest, each region taking at most its need: the prompt's target and preview; more choice rows (the choices go on one line when they fit the width, otherwise one per row, scrolling with the selection); while no prompt is open, the queue (up to 3 rows and `+N queued`) and composer growth (up to a third of the rows); and the rest to the transcript. No number of choices can take a mandatory row.

    When the target does not fit its rows, the prompt shows its first rows and `target continues (Ctrl+O)`, and choosing an allow choice, by Enter or digit, stays disarmed until the user opens the detail view once, so a call is never approved on a target the user could not see. Denying needs only the arming delay: Esc, or choosing `deny`, works without opening the detail view. A preview that does not fit folds behind `+N rows (Ctrl+O)`. At 60×12 with a turn running, a prompt open and messages queued this gives status 1, working 1, composer 1, transcript 2, title and choices 2, queue 1 and target 4; with ten choices that do not fit on one line and a one-row target, the choices get 4 rows and scroll. The composer scrolls inside its rows.
  - **Detail view.** With a prompt open, Ctrl+O opens a scrollable detail overlay of the whole target, input and preview. Closing it answers nothing.
  - Esc answers `deny` for a permission prompt. Esc on a question goes on to the running turn.
  - **Ctrl+C by layer.** The first match wins: an open overlay closes; a non-empty answer being typed is cleared; a non-empty draft is cleared, and Up brings it back; otherwise, while a turn runs, it sends `interrupt`, as Esc does, which also withdraws an open prompt; otherwise, idle with an empty draft, it shows `Ctrl+D or /quit exits`. Ctrl+C never answers a prompt.
  - **Free text.** A question whose `allow_text` is true, with or without choices, offers `type an answer` as its last row. Choosing it sets the current draft aside, and the composer edits the answer in a separate answer buffer; Enter sends it as the answer. The answer buffer and the set-aside draft both count against the one 4 MiB editing budget (D14). Text returned while the answer editor is open, a refused or dropped send, goes to the front of the set-aside draft, never into the answer. After the answer is sent, refused, withdrawn or abandoned with Esc, the set-aside draft comes back unchanged. An answer over the 1 MiB encoded-line limit is not sent: the notice `answer too large to send (limit 1 MiB)` shows and the answer stays in the composer.
  - Waiting prompts queue as the line client's `PromptState` does.
- **Rejected:** A modal overlay over the transcript, which hides the context the user needs to judge the call.
- **Reversal cost:** low
- **Important:** yes, it changes what users see
- **Chosen by:** agent

### D9: Session grants: run-memory grants in the gate, carried through execution

- **Choice:** The gate gets one step, `SessionGrants.match(call)`, placed where it would otherwise open a prompt (order below).
  - **Offered:** `allow-session` is offered for `read`, `write`, `edit`, `grep`, `find` and `ls` on a resolved path, on every platform. For `bash` it is offered only on a POSIX shell, only when `tokenizeSimple` accepts the command, its program resolves through `resolveProgram` (an absolute `PATH` entry outside the workspace) and its effective working directory is inside the workspace. A `bash` call on PowerShell gets no session grant, because Kehai cannot prove a PowerShell command is one simple command; file tools on Windows still do.
  - **Prefix proposal.** A deterministic function of the shell proof's parse. `tokenizeSimple` reads single and double quotes and rejects every backslash outside single quotes, and inside double quotes (`lib/src/shell/proof.dart:33-87`); this change does not widen what it accepts. Its internal result gains a `quoted` flag per word, set when any part of an accepted word was quoted (`"test"` and `te"st"` both count). A command the proof rejects, such as `te\st`, stays ineligible for a grant. The argv and the proposal both come from that one parse, so no second parser can disagree with the proof. Starting at the second word, the proposal takes consecutive words while each one is unquoted, matches `^[a-z][a-z0-9_-]*$`, and at most 2 have been taken. It stops at the first word that fails: an option, a word with `/`, `.`, an uppercase letter or any other character, or a quoted word. If it took no word, the proposal is the whole argv; otherwise it is the program plus the words taken. The rule cannot tell a subcommand from a bare operand, so `rm build` proposes `rm build`; the prompt shows the prefix and what it would cover, and the user decides. The user can lengthen the prefix word by word up to the whole argv, never shorten it below the proposal.
  - **Exact grants.** A prefix equal to the whole argv is an exact grant: it covers only the identical argv, never a longer one. So `rm -rf build` granted as proposed covers `rm -rf build` and nothing else. The grant records its match mode, `prefix` or `exact`, and the prompt names it: `allow for this session: dart test …` for a prefix, `allow this exact command for this session` for an exact grant.
  - **Program and directory identity.** `resolveProgram` checks a candidate's canonical path but returns the candidate (`lib/src/shell/direct_exec.dart:26-62`), so a link retargeted later would still compare equal by name. A grant therefore stores the program's canonical path (the real path of the resolved candidate) and the workspace root. A call matches only when its program resolves to the same canonical path and its working directory's real path is inside the workspace. The directory does not have to equal the granting directory: `dart test` granted in the root also covers it in `packages/x`.
  - **Binding at the prompt.** When the gate offers `allow-session` for `bash`, it resolves the program and the working directory once and puts the canonical program path in the prompt's `grant` item (D10); the decision keeps both. The client shows both as part of the prompt's target: `program /opt/sdk-a/bin/dart` and `in <directory>`, under the target-visibility rule, so a grant is never approved for a program the user could not see. When the answer arrives, the gate resolves them again: if either changed while the prompt was open, the call is refused `program changed since approval` or `directory changed since approval`, as the target-moved check refuses a moved file, and no grant is made. So the grant binds exactly the program the user was shown.
  - **Granting:** an `allow-session` answer goes through the same target-moved check as `allow`. The granting call runs through the same checked direct start as covered calls (below), with the program and directory bound at the prompt, whether its record says `scope: session` or, with the table full, `scope: once`. The granting call and its covered calls therefore run under one rule. The grant table keeps installed grants and reservations. When the gate builds the granting record it reserves a slot synchronously, in the same step that picks the record: with a slot it writes `{decision: allow, by: answer, scope: session, grant: {id, kind, …}, target, sha256?}`, without one it writes `{…, scope: once, reason: grant table full}`. The runtime's commit callback for that record turns the reservation into an installed grant, so a covered call is never allowed before the granting decision is durable. A failed append or a stale writer owner releases the reservation, and nothing is installed. Two answers at 255 grants therefore get one session grant and one `scope: once`.
  - **One owner for the reservation.** The gate allocates the reservation and returns it inside its stage outcome as a handle; from then on the tool runtime owns it until it is installed or released. The granting decision reaches the journal only in the call's `running` record (`lib/src/tools/runtime.dart:770`), whose commit callback installs the grant. Every other path releases the handle and strips the grant from the permission record before anything is written: when cancellation wins the stage race (`lib/src/tools/runtime.dart:1014-1031`), a continuation on the abandoned stage releases any reservation its late outcome carries; when the stage returned but the call is cancelled before the `running` record is submitted, the runtime's cancelled terminal record, which takes the pending fields (`lib/src/tools/runtime.dart:1072-1079`), carries the permission record rewritten as `{decision: allow, by: answer, scope: none, reason: cancelled before the grant was recorded}`. So a `scope: session` record exists exactly when a grant was installed.
  - **Cancellation cutoff.** The cutoff is the writer's queue-head decision, as ADR 0016 sets it for other records. A cancel that wins before the writer takes the granting record at its queue head drops the record and releases the reservation. Once the writer has taken it, the record is appended: when its flush commits, even after the cancel and even when the flush was held, the grant is installed, so the table always matches the journal. The call itself still ends cancelled.
  - **Order with yolo and user rules.** Grants are not user rules and do not come from the user configuration file; ADR 0020 records them as a second, run-local source of allows. The gate checks a grant only at the point where it would otherwise open a prompt: after credential refusal, hooks, the built-in list, user rules and yolo. Under `--yolo` no prompt opens, so calls record `by: yolo` as today and no grant is ever offered.
  - **Grant kinds:** `prefix` (argv prefix, match mode `prefix` or `exact`, canonical program path, workspace root) and `path` (tool and resolved real path). Each grant has a run-local id `g-<n>`.
  - **Covered calls:** a match records `{decision: allow, by: session, grant: {id, call: <granting call key>, kind, match, prefix, program, root} or {id, call, kind, tool, path}, target}`, so the record states the whole grant even if the granting call is later rewound. The shell tool treats `by: session`, and `by: answer` with an `allow-session` answer, like `by: user` and starts the argv directly with no shell (`lib/src/tools/bash.dart:143-165`), with one addition: the gate's decision carries the canonical program path and the canonical working directory it checked, and `startDirect` gains `expectedProgram` and `expectedDirectory`. Right before starting the process it resolves the program again and takes the real paths of both. It refuses `program changed since approval` or `directory changed since approval`, starting nothing, when either differs or the directory has left the workspace. It then starts the checked candidate with the checked directory. The candidate path is started rather than its real path because multi-call programs read their invoked name. **Boundary:** the check and the start are separate system calls, so a link retargeted in between, or a program whose bytes were replaced at the same canonical path, is not detected; the grant binds a path identity, not file contents. File tools run their existing target binding; a covered `edit` has no shown bytes, so its record has no `sha256`, and the edit tool's own checks apply as for a user-rule edit.
  - **Lifetime:** grants live only in the engine run's memory, at most 256. A rewind committed in the run clears every grant, so later calls prompt again; the grants were given in a history that no longer exists. A child engine's grants are its own; relayed child prompts show `allow` and `deny` only, as today (`lib/src/tools/agent.dart:276-298`), so no grant is made through a relay.
  - Matching reuses `tokenizeSimple` and the user-rule resolution, so a grant never matches more than a user argv rule of the same prefix would.
- **Rejected:**
  - Exact-text grants for PowerShell. Identical text can still be a pipeline or a chain, which the owner excluded.
  - Grants rebuilt from the tree on resume (the owner chose run-only, S6).
  - Writing grants into user config, which turns a session answer into a durable rule.
- **Reversal cost:** medium
- **Important:** yes, it binds future changes (the permission record shape) and T6 risk
- **Chosen by:** user (S6, S7), with the shape chosen by agent

### D10: Prompt choices and grant data travel in the prompt item

- **Choice:** `PromptItem` gains `choices` and `allow_text` (both always present in new engines; a relayed child question keeps its own) and, when `allow-session` is offered, `grant` (`{kind: prefix, argv, proposed, program}`, with the canonical program path, or `{kind: path, tool, path}`). `answer` gains an optional `prefix`, an integer word count, which the engine checks against the argv it proposed. The line client keeps sending `allow` and `deny`, and its menu is unchanged.
- **Rejected:** Free-form answer text that encodes the prefix, such as `allow-session:dart test`. Parsing quoted words out of answer text repeats the tokenizer on the client and invites mismatches.
- **Reversal cost:** high (an RPC v1 field)
- **Important:** yes, it binds future changes
- **Chosen by:** agent

### D11: Live model and effort selection is a per-exchange snapshot

- **Choice:** An `EngineSelection {model, effort, window, windowEstimated, policy}` holder is set at startup by ADR 0013's precedence and changed only by `select`.
  - **Selecting a model:** only while no exchange runs. `select` with a `model` during an exchange is refused with `cannot switch model while a turn runs`; an effort-only `select` is accepted at any time and applies from the next exchange. Compaction boundaries are made only inside exchanges, so no boundary can appear between an accepted model switch and the next admission. The effective context window and compaction policy are resolved for the new model the way the driver resolves them for a request, qualified by provider and route (`lib/src/loop/driver.dart:187-204`, `lib/src/loop/driver.dart:250-279`); the backend's model metadata that the CLI passes at startup is an input to that resolution, not the effective capacity (ADR 0015). The switch is refused when the model's provider or route differs from the session's, or when the current context's selected native compaction boundary was made under another model, because the compacted history exists only in that model's opaque item (ADR 0015).
  - **Admission check.** Each `submit` checks the selection against the committed history again before admitting the exchange; a rewind between the switch and the submit is the only way it can have changed. On a failure the `submit` is refused with the same message, nothing is admitted, the selection stays as it is, and the client returns the text to the draft. Queued input is never run under a model the user did not see in the status line.
  - **Reasoning items:** a rule on the model alone, applied before any boundary check. The request builder leaves out an opaque reasoning item of a step recorded under another model, whatever else in the lineage also differs (instructions captured again for a new exchange, ADR 0012, or tool definitions): with no boundary, when the step's provider, route or model differs from the request's; at or after a boundary, when its model differs and its provider and route match. Those steps' messages, calls and outputs stay. The step's lineage gives provider, route and model, and every step records `model` (`lib/src/loop/driver.dart:744-756`); a step with neither counts as differing. Today, without a boundary, nothing is checked and every item is forwarded (`lib/src/loop/request_builder.dart:572-589`, `lib/src/loop/request_builder.dart:650-664`), so the filter is new projection code, not a relaxed check. ADR 0015's checks then run unchanged on what is left: a boundary, and suffix items with any other mismatch, are still refused as before. Leaving out an item forwards nothing from another model and restores nothing discarded.
  - **Per exchange:** at admission the driver copies the holder into an `ExchangeSelection`. Every step, permitted retry, steered step, tool context and child launch of that exchange reads that copy, never the holder. The constructor `effort`, `model` and window fields become per-exchange parameters.
  - **Status:** the holder has a `selection` counter that every accepted `select` raises. The `select` reply, which is reliable, carries the counter, the model, the effort and a full status (usage, capacity and the `(selection, offset)` pair) computed in the same serialized step, so the client never depends on a status event for them; no separate status is sent after a `select`. Applying the reply raises the client's floor to that pair, so any status of an earlier selection, however late it arrives, is dropped. Every `compaction_status` is projected in the output pump's serialized materialization, as today (`lib/src/rpc/server.dart:276-297`), and names the counter and the committed journal offset it was computed at. The client applies one only when its `(selection, offset)` pair is greater than or equal to the last applied, compared counter first; two statuses for the same selection are ordered by offset. The exchange-end `compaction_status` is droppable, as it is today; a dropped one is replaced by the next status or by the snapshot, whose compaction status carries the same pair.
  - **Compaction detail.** The status line stays compact. A client command `/context` opens an overlay of the current `compaction_status` in full: provider, route, policy and its source, capability state and reason, the selected boundary, budget quality, and calibration state. Unknown usage reads `unknown`, distinct from `estimated`, and a policy that is stopped or unsupported shows its reason. The status line marks such a policy with `compaction: stopped (/context)`.
  - **Resume:** earlier `select` commands are ignored for effort (ADR 0013, unchanged). With no `--model` or configured model, startup uses the model of the session's last step (`lib/src/cli/rpc_command.dart:396-416`). A model chosen with `select` therefore carries over once an exchange has run under it, and an effort does not. A model chosen and never used before exit is not kept. This is recorded, not changed.
- **Rejected:**
  - Applying a switch from the next step. A single exchange would mix efforts across its steps and children.
  - Accepting any listed model and letting the next request fail on continuity. The user would see a model in force that cannot run.
  - Accepting a model switch while an exchange runs. The running exchange could commit a boundary under the old model after the switch was accepted.
- **Reversal cost:** medium
- **Important:** yes, it binds future changes (narrows ADR 0013 and ADR 0015, recorded in ADR 0020)
- **Chosen by:** user (S3), with the semantics chosen by agent

### D12: Steering: queued in `meta/requests`, attached by the step record

- **Choice:**
  - **Known ids first.** As `submit` does today (`lib/src/loop/driver.dart:510-545`), a `steer` first looks its id up in `meta/requests`. A known id is answered from its record, a duplicate with its recorded state or a collision, before any check of the exchange, the queue size or idleness, so a repeat after the exchange ended, after a rewind or with 16 steers waiting reports what happened to it. The fingerprint covers the type `steer`, the id, the exchange key and the text. Only a new id goes through the checks and the reservation below.
  - **Admission.** `writer.admit` gains an optional `details` map that is written in the same `set` record as the fingerprint, state and turn. A steer is admitted with `details {kind: steer, exchange, text, order}`, where `order` is the exchange's allocation counter, raised by every reservation; a failed reservation leaves a gap. `meta` survives rewind, so a queued steer is never resurrected or lost by one. At most 16 steers wait per exchange, reservations included.
  - **Reservations.** The driver checks the exchange, takes the next order and adds a `reserved` entry to the exchange's queue in one synchronous step, with no `await` between them, and only then calls `writer.admit`. The entry then has exactly one outcome:
    - the writer appended a new admission → `admitted`, eligible for a step, and the reply is `admitted`
    - the writer found an existing admission with that id (a race with another new send of the same id), or threw a collision → the entry is removed, nothing is delivered, and the reply reports the duplicate or the collision; the writer is unaffected and the exchange goes on
    - the append or its flush failed → the writer is `broken`, as for every failed append (`lib/src/session/writer.dart:994-1003`), and the RPC server shuts down on the storage error as today. The entry is never listed, because no step record can be appended after it. Whether the admission line reached the disk is not known, and recovery handles both cases: when the record survived it is an admitted steer no step lists, recorded `dropped: interrupted` on the next open and shown as undelivered (below); when it did not, nothing exists, and the client's exit printout shows the text as sent with unknown delivery (D19).
    
    The same holds when the writer is no longer owned by this engine: every later append fails, and the engine shuts down. Only `admitted` entries are ever listed in a step record. Before creating a step, the driver waits until no entry of the exchange is `reserved`; the wait is short, because those admissions are already ahead of the step record in the writer's queue. The step record lists the `admitted` entries in order, and the writer appends it only while the driver still owns the exchange, as for every step record.
  - **Commit point.** Before creating each step after the first, the driver takes the exchange's queued steers in order and lists them in the step's creating `set` record as `steers: [{request, text}]`. The writer appends in call order, so a steer's admission record always precedes the step record that lists it. A steer is delivered exactly when a step record lists it.
  - **Settlement is decided at the writer's queue head.** The driver enqueues the guarded step record and, with no `await` in between, one settlement operation per listed steer, so nothing else can enter the writer's queue between them. Each settlement decides at its queue head from the tree as it stands: when the step exists and lists the request, it completes the request with outcome `{step}`; otherwise it records the request `failed` with `dropped: stale exchange`. A guarded refusal of the step record (the exchange is no longer `running`, `lib/src/loop/driver.dart:1184-1195`) is not a storage failure: the writer stays usable, the settlements record every listed steer dropped, and the driver then settles every other admitted steer of that exchange the same way and stops the exchange without an end record, as it does today for a stale exchange. So a steer whose exchange lost ownership is dropped visibly in the same run, never left admitted. No caller rewinds a session while an exchange runs today; a rewind enqueued later lands before the step record, which is then refused, or after the settlements, which are then final, and never between them, so the live outcome and the recovery rule agree.
  - **Projection.** The request builder adds a step's steers as user messages after the previous step's call outputs and before the step's own output. It does this for the step being built and for every earlier step that lists steers, whatever its final state. The sensorium item stays last. Steers of steps before or at a selected compaction boundary are left out with the compacted history.
  - **End of an exchange.** When a step completes with no calls, the driver looks at the queue:
    - an `admitted` entry → the exchange continues with another step
    - only `reserved` entries → it waits for their outcomes, then looks again; steers that arrive meanwhile are reserved as usual
    - empty → in the same synchronous step, it marks the exchange closed to steers

    The exchange therefore closes only at a moment when its queue holds no reservation and no admitted steer, and a rejected duplicate or collision never causes an extra step. A failed append ends the engine instead, as above. A steer that arrives after the close is refused `idle`. Then the end record, the request completion and the cleared running flag follow (D14). An exchange that ends `done` never has a queued steer.
  - **Dropping.** When an exchange ends `cancelled`, `failed` or `stopped`, or at the step limit, with steers still queued, the driver closes it to steers, waits for any `reserved` entries' outcomes, and records each `admitted` one `failed` with `dropped: <state>` or `dropped: step limit`, before the end record.
  - **Recovery, in the writer.** Recovery belongs to the writing open, so every writing-open consumer gets it, not only the RPC driver. `_finalizeRequests` first settles each admitted request of kind `steer`: if a step record of the steer's own exchange lists its request id, the request is `completed` with that step; otherwise it is `failed` with `dropped: interrupted`. Then every other admitted request keeps the `effect-uncertain` rule. Matching on the exchange, not only the id, keeps a fork correct: a fork copies the parent's steps with their `steers` lists but starts with an empty `meta/requests`, so a new `s1` in the fork for exchange 20 cannot be matched by a copied step of exchange 12. Settlement is durable, and notifying the user is separate from it (below).
  - **Undelivered steers stay listed until dismissed.** A dropped steer is a `failed` request of kind `steer` with a `dropped` reason, so it is visible in every snapshot's `meta/requests`, whichever run dropped it, and whether or not any client was connected then. A new `dismiss` command `{id, request}` records `dismissed: true` on such a request; it is idempotent and refused for any other request with `not a dropped steer`. A steer is undelivered-and-unseen exactly while it is dropped and not dismissed. This replaces a one-time notice: a start that fails before `hello`, a second crash, or a recovery cut partway loses nothing, because the list is read from the tree, not from what one open did.
  - **Partial prefixes.** Every journal prefix reconciles:
    - admission record missing → nothing exists
    - admitted, no step of its exchange lists it → dropped on recovery
    - a step of its exchange lists it and the request is still admitted → completed on recovery
    - completed → final

    A model or tool failure before the step record is appended leaves the steer queued for the next step or for the drop rule; a guarded refusal drops it at once (above); a storage failure stops the engine. A cancel after the record commits counts as delivered: the steer is user input recorded on that step, whether or not the provider received it.
  - Nothing cancels a running stream or call: the user presses Esc for that.
- **Rejected:**
  - A separate `body/steers` node written at delivery. That needs three independent records (node, request completion, step) with no single commit point.
  - Interrupting the current step and restarting with the steer appended. That wastes a running tool call and breaks the "no replay of uncertain effects" rule.
- **Reversal cost:** high (step record shape, writer recovery and request projection)
- **Important:** yes, it binds future changes (narrows ADR 0008's recovery rule and ADR 0011's failed-step projection rule, recorded in ADR 0020)
- **Chosen by:** user (S4), with the mechanism chosen by agent

### D13: `result` reads raw lines below the composer

- **Choice:** `reader.dart` gains `readLines(file, descriptor, from, count, maxBytes)`, which returns raw lines with `from`, `to`, `total` and a `cut` flag, without the model-facing composition. `readMore` is unchanged. The `result` command:
  - accepts only a handle equal to the `result.handle` of a call node in the current tree
  - refuses `lines` below 1 and `from` equal to 0 with `invalid range`; a positive `from` past the last line returns no lines and the `total`
  - clamps a negative `from` to line 1 after counting from the end
  - stops at 400 lines, or before the line that would take the JSON-encoded `lines` array past 64 KiB, so the byte cap holds on the wire after escaping
  - returns a single line too long for the cap cut at a character boundary, so that the whole encoded array `["…"]` stays within 64 KiB, with `cut: true`; the client shows `line cut at 64 KiB` under it, and the next read starts at the following line. The rest of that line is not reachable from the client, which says so.
  - returns no lines for an empty result

  **Reading.** `readLines` streams the file in 64 KiB chunks and decodes lines incrementally. It keeps at most the reply's 64 KiB of text plus one chunk; for an overlong line it keeps the part that fits and skips the rest up to the next line feed without holding it. A read scans the stored file at most once, so its cost grows with that file's size only.

  **Concurrency.** The server answers `result` without pausing command reading: the read runs as its own task and replies when done, so `interrupt`, `answer` and `steer` are never queued behind a long read. The engine runs at most 4 reads at a time; a fifth is refused at once with `busy: too many result reads`, and other commands are unaffected. On end of input or a fatal shutdown, the engine cancels running reads, which stop at their next chunk, and drops their replies; shutdown does not wait for more than that one chunk. The client keeps at most 4 reads in flight and caches at most 64 pages. It reads only for cards in the visible window and one window above and below it; queued reads are keyed by (generation, handle, range), so a request already queued or in flight is not sent again, and a queued read whose card has left that range is dropped before it is sent. Visible cards are served before the lookahead. Each read carries the client's mirror generation, which a resync raises; a reply for an older generation is dropped, so it cannot refill an invalidated page.
- **Rejected:**
  - Returning `readMore` text, which carries a header and a paging line and cannot give a short tail.
  - Reading result files from the client process, which breaks the thin-client boundary (ADR 0004) and the descriptor checks (ADR 0010).
- **Reversal cost:** medium
- **Important:** yes, it binds future changes
- **Chosen by:** agent (S9)

### D14: The client queue is draft state, sent only after a `done` exchange

- **Choice:** While a turn runs, Enter moves the draft into the queue.
  - When the update completing the exchange's request arrives with `done`, the client submits the queue joined by blank lines.
  - When the exchange ends any other way, the queue goes back to the front of the draft.
  - **Alt+M transfers.** Alt+M moves the whole queue and the draft, joined by blank lines, into one pending send in a single step, leaving both empty, and sends it as one `steer` (as one `submit` when idle). On refusal or drop the whole payload returns to the draft. Text the user queues with Enter after the transfer is a new queue, and only that queue goes out when the exchange ends `done`.
  - **Encoded size checked before transfer.** Before the queue is submitted at `done`, and before Alt+M transfers, the client encodes the command and checks the 1 MiB line limit, JSON escaping included. When it does not fit, nothing is sent and nothing moves out of place, except that at `done` the queue goes back to the front of the draft, because it is no longer sent by itself; the notice is `too large to send in one message (limit 1 MiB)`. The user then edits the draft and presses Enter.
  - **Pending sends.** Each sent text is kept under its request id until its outcome is known. Only the correlated reply resolves whether a command was admitted; replies are reliable, so a resync never loses one. A pending send whose id is absent from a snapshot stays pending, because the snapshot may have been taken before the engine read the command. After an `admitted` reply, the request's state in the mirror decides the rest, from an update or a snapshot alike.
  - **One reconciliation.** Replies, updates and snapshots all feed one idempotent step that compares each pending send and the watched exchange with the mirror. Ending the watched exchange is handled once per exchange key, whether the client learns of it from an update or from a snapshot after a dropped update: on `done` it submits the queue, otherwise it returns the queue to the draft.
  - **Returned text goes to the draft, never the queue.** The queue holds only text the user put there with Enter, and only the queue is ever sent without a key press. A refused `submit` or `steer`, a dropped steer, and a queue whose exchange ended other than `done` all go back to the front of the draft, ahead of anything typed since, and the draft is never sent by itself. So a steer refused because the exchange had just closed, or because 16 steers were waiting, stays in the draft even if the exchange then ends `done` and the queue goes out. Several returned texts keep the order in which they were sent, oldest first, whatever order their outcomes arrived in, and in whichever order the refusal and the exchange end arrive, from an update, a reply or a snapshot.
  - **Bound.** The draft, the queue and every pending or admitted-but-undelivered sent text of this client run, with their joining blank lines, count against one 4 MiB budget. Typing or pasting that would exceed it is refused with a notice, so returning text can never break the bound. At most 16 steers and one `submit` are pending at once, the engine's own limits.
  - A steer's row reads `steering` until a step lists it.
  - Alt+Up pulls the last queued item back into the draft.
  - The engine side makes the completion update a safe point to submit: the driver clears its running flag in the same synchronous continuation as the request completion, before any later command is read.
  - **Undelivered steers from earlier runs.** At start and after every resync, the client lists the snapshot's dropped steers that are not dismissed (D12) and are not its own pending sends. When there are any, the status line shows `N undelivered steers (Alt+U)`. Alt+U opens a bounded overlay listing them oldest first, each with its exchange, reason and first line. On one, Enter puts its text at the front of the draft and sends `dismiss`; `d` sends `dismiss` alone; `y` copies it. A text that would take the draft past the 4 MiB budget is not moved: the overlay shows `draft full: copy it with y`. Nothing is sent as input by itself, and the drafts of earlier runs never enter the budget unasked, so a session whose dropped steers add up to more than 4 MiB still opens. An in-run drop returned to the draft is not dismissed then: a draft change is not acknowledgement. The client sends `dismiss` for it only when the user acts on the text: when a `submit` or `steer` whose payload contains it is admitted, or when the user clears the draft that held it with Ctrl+C. If the client stops before that, the steer is listed again on the next start: the notice is at least once, never lost.
  - The queue is not sent to the engine before Alt+M or the turn's end, so it stays client draft state, never conversation state (ADR 0001).
- **Rejected:** Submitting each queued message as its own exchange. That starts several model turns unattended.
- **Reversal cost:** low
- **Important:** yes, it changes what users see
- **Chosen by:** agent

### D15: Copy goes through a platform route

- **Choice:**
  - On Windows, the Win32 clipboard API (`OpenClipboard` and `SetClipboardData` with `CF_UNICODETEXT`, through the existing `win32` dependency).
  - Elsewhere, OSC 52 when the terminal advertised it in the experiment, else `wl-copy` or `xclip` found on `PATH` and given the text on standard input.
  - Otherwise, the "copy unavailable" notice.

  At most one clipboard operation runs at a time. Its 2 s deadline, on the injected clock, starts when the operation starts and covers starting the helper, writing the text to its standard input, closing it and waiting for it to exit, so a helper that never reads its input times out like one that never exits. On the deadline the helper is killed, its pending write is abandoned, and the notice is `copy failed: timed out`. If the deadline passes while the helper is still being started, the client keeps the start's future: when it later yields a process, that process is killed at once and never written to. While such a late start is outstanding, a new copy is refused with `copy failed: clipboard helper not responding`, so at most one helper process exists at any time. Shutdown applies the same rule to a start still in progress: the process is killed when it appears and never written to; shutdown waits for the start to settle with a 1 s hang guard, and when the guard fires it notes `clipboard helper start did not finish` and goes on. A copy asked for while one runs replaces any copy still waiting, so at most one waits. Shutdown kills a running helper, drops the waiting copy, and does not wait for either. G2 records which route each qualified terminal used and whether the text arrived.

  Paste never writes the clipboard (D2).
- **Rejected:** OSC 52 everywhere. Assumption A4 is that GNOME Terminal (VTE) and conhost ignore it, so the copy would fail silently.
- **Reversal cost:** low
- **Important:** no
- **Chosen by:** agent

### D16: Code placement and dependency

- **Choice:**
  - `lib/src/tui/input/` holds the decoder and the Windows reader, importing nothing from `kehai`. It is client code, not shared infrastructure: under ADR 0014 it would move to an incubated workspace package only when a change needs it outside the client, and be extracted later. No package is created now.
  - `lib/src/tui/` holds the backend, model, views, exit printer and clipboard.
  - `tool/tui_probe.dart` is the experiment harness.
  - `nocterm` is pinned to exactly `0.9.0`, because the client depends on binding behaviour (D1, D2) that a minor release could change.
  - The AOT binary size before and after goes into the evidence.
- **Rejected:** An incubated `packages/terminal_input` now. ADR 0014 creates a package only when a consuming change needs it.
- **Reversal cost:** low
- **Important:** yes, it binds future changes (dependency pin)
- **Chosen by:** user (S2), with the placement chosen by agent

### D17: Week-one experiment with gates, before client features

- **Choice:** The first build groups produce the backend, the decoder, binding start-up, a stub transcript and `tool/tui_probe.dart`. The probe has four subcommands:
  - `keys` records every chord in the key map
  - `paste` compares a paste with the fixture `test/fixtures/tui/paste_200.txt`
  - `binding` runs the binding without `runApp`
  - `render` measures the transcript workloads

  `keys` and `paste` run the production decoder and the production router with the client's key map, and record the action each chord reached in each layer (composer, prompt, overlay), not only the bytes. Every evidence file records the build revision, the resolved dependency versions from `pubspec.lock`, the executable's SHA-256, the selected renderer, the workload's identity (fixture names and their SHA-256), the hardware, the OS, the terminal and its version, and the window size. Probe runs on terminals are `[user]` tasks: the owner supplies the keys and the paste and confirms what the screen shows. Everything that compares decoded events, routed actions, fixture bytes and emitted control sequences is an assertion in the probe, which writes pass or fail per check into the evidence file, so no gate depends on reading a log by eye. The declared sizes are S-A 100×30 and S-B 200×60, on Windows Terminal, conhost and GNOME Terminal under WSLg. The gates:
  - **G1, go/no-go (owner mandate): multi-line paste.** On all three terminals at both sizes:
    - exactly one paste event, delimited by bracketed paste markers
    - text equal to the fixture after CR LF and CR become LF
    - no submit
    - no OSC 52 in the logged output bytes

    A terminal that fails stops the change, and the owner gets the evidence.
  - **G2, go/no-go: chords.** On each terminal:
    - the bytes Enter and Ctrl+J send (CR or LF) are recorded
    - a newline key: on Windows terminals at least one of Shift+Enter and Ctrl+J arrives distinct from Enter (the owner's choice, S8); on GNOME Terminal Ctrl+J does. Which of them arrive is recorded, and the composer hint shows only those (D3)
    - Ctrl+C arrives as its own chord, and the router takes it to the action its layer defines (D8): with a non-empty draft it clears it, and with an empty draft during a running turn it sends `interrupt`
    - the clipboard route used for a copy, and whether the text arrived
    - every other chord in the key map arrives distinctly: Alt+M, Alt+U, Alt+Up, Alt+/, Alt+L, Esc, Ctrl+O, Ctrl+D, PgUp, PgDn, Ctrl+Up, Ctrl+Down, Ctrl+Home and Ctrl+End

    A Windows terminal with neither newline key, or a missing Alt+M on any terminal, stops for an owner choice; the client does not substitute a chord the owner did not choose. Any other missing chord gets a second binding recorded in the key map.
  - **G3, go/no-go: binding start-up.** No file under `~/.nocterm`, no listening socket created by the process, Ctrl+G inert, the terminal restored after a normal exit and after a forced uncaught error, and a minimal custom render object painting a clipped row range.
  - **G4, branch: renderer budget.** Release AOT, warmed, controlled null sink, at both sizes. Layout+paint, diff and emission are measured separately. The targets are p95 redraw ≤16 ms and p95 append ≤1 ms (append: one streamed delta to a dirty block, through to the emitted frame). The workloads use 5,000 transcript lines with these block mixes:
    - (a) many short blocks
    - (b) one 2,000-line block streaming while the others are settled
    - (c) folded and unfolded cards
    - (d) a width change
    - (e) ten width changes in a row, each before the previous rewrap finished
    - (f) a search with no match over all 5,000 lines, with one 2,000-line block
    - (g) one block holding a single 4 MiB line, scrolled, resized and searched
    - (h) one block holding a base character followed by 1 MiB of combining marks, scrolled and resized

    For (e) to (h) the budget applies to every frame while the work runs in slices (D5). The first experiment and the final measurement of the production projection use the same `render` subcommand, fixtures, warm-up and measurement boundaries, so the renderer decision rests on one harness.

    The hardware and OS are recorded. Pass keeps the lazy list. A miss means building the one-pass render object (D6) and measuring again; a second miss goes to the owner. Terminal flush time is measured per terminal and reported separately, outside the budget. The selected renderer is measured again with the production projection before the exit criterion is claimed.
  - **G5, record only:** binary size, cold start to first frame, and DEC 2026 support and tearing (D7).
- **Rejected:** Building features first and measuring at the end. Then a paste or renderer failure would cost the whole change.
- **Reversal cost:** low
- **Important:** yes, it changes what users see (the gates can stop the change)
- **Chosen by:** user (S2 gate), with the gate design chosen by agent

### D18: Test tiers

- **Choice:** Tests follow the existing in-process patterns (`test/rpc/server_test.dart`, `test/permissions/gate_test.dart`):
  - **Pure tests:** the decoder fed byte fixtures, including every split point of a stream; model reducers on a fake clock; prefix proposals.
  - **Component tests:** nocterm's exported test binding renders the views to a text buffer (assumption A5).
  - **Engine tests:** the in-process RPC server for `select`, `steer`, `result`, choices and grants, with writer, gate, shell, builder and driver tests at their own seams. Writer reopen tests cut the journal at each record of a steer's life.
  - **Process tests:** the CLI choice between the line and fullscreen client.
  - **Benchmark:** the renderer measurement is an opt-in benchmark (`tool/tui_probe.dart render`) that writes evidence; it is never a CI assertion.
  - No test asserts elapsed time. The arming delay, the lone-Esc wait and the working-row clock use an injected clock, and real time is only an outer hang guard.
- **Rejected:** Pseudo-terminal end-to-end tests in CI. Real terminal behaviour is what the experiment measures, and a PTY harness on Windows CI would be the slow, flaky tier the project's test rules forbid.
- **Reversal cost:** low
- **Important:** no
- **Chosen by:** agent

### D19: Shutdown order and exit printout

- **Choice:** One `ClientShutdown` owns the exit. On every path it runs once, in this order:
  1. Stop input: set the Windows reader's stop event, or write to the POSIX reader's stop pipe. Each reader waits on its stop signal in both of its waits, for input and for handoff credit, so it leaves either one. It answers with a `stopped` message after its last console call. Shutdown waits for that message, with a 1 s hang guard; if the guard fires, it notes `input reader did not stop` and goes on.
  2. Stop frames.
  3. Restore the terminal: leave the alternate screen, turn off mouse, paste and keyboard modes, and restore console or termios modes. The restore is idempotent and is also run by the zone error handler.
  4. Close the engine as the line client does, with its existing shutdown limit.
  5. Write the transcript to standard output in folded form, through the safe text form: prompts, steers, answers, one line per call in the line client's format, and usage footers. At most the last 20,000 lines are written, after an `<n> earlier lines omitted` line when cut, followed by `kehai --session <id>`.
  6. Write the text that is in no transcript, each part under its own heading and only when non-empty: `sent, delivery unknown (request <id>)` for each pending send with no reply, `queued, not sent` for the queue, and `draft, not sent` for the draft. Confirmed refusals and drops are already in the draft, so the headings never mix outcomes. This text is bounded by the 4 MiB budget (D14), goes through the plain safe form, and is never replayed by the client.

  Each step runs even if an earlier one threw; errors are collected and printed after step 3, and the exit code is 1 if any step failed. The reader hands batches over through a port with at most 4 unacknowledged batches, so a stalled client stops reading instead of buffering without bound.

  **Engine diagnostics.** The line client forwards the engine's standard error straight to its own (`lib/src/client/engine_process.dart:76-86`). In the fullscreen client those bytes would bypass the renderer and the safe text form. The fullscreen starter instead keeps the engine's standard error in a 64 KiB ring, decoded as UTF-8 with malformed bytes replaced, and shows `engine wrote diagnostics (shown after exit)` once. After step 3 the ring is written to standard error through the plain safe form (D21), after `<n> earlier bytes omitted` when it overflowed. The line client's forwarding is unchanged.

  **Signals.** On Linux, `SIGTERM` and `SIGHUP` start the same shutdown; `SIGINT` stays the Ctrl+C action (D4). On Windows, console input mode leaves `ENABLE_PROCESSED_INPUT` off, so Ctrl+C arrives as a key and goes to the Ctrl+C action; a console close, logoff or shutdown event starts the same shutdown. The engine child keeps its existing signal handling, and shutdown closes it through step 4 only.
- **Rejected:** Printing nothing and only the resume hint. Users would lose the scrollback that the alternate screen took away (S1).
- **Reversal cost:** low
- **Important:** yes, it changes what users see
- **Chosen by:** agent

### D20: No client history file

- **Choice:** Up on an empty draft recalls the prompts submitted in this client run, then the session's exchange prompts from the tree, newest first. The client writes no file of its own.
- **Rejected:** A `history.jsonl` across sessions. It needs a confidentiality check on every platform and a policy for concurrent clients, and it adds a file of prompts outside the session for little gain in M2.
- **Reversal cost:** low
- **Important:** yes, T6 (no new store of prompts)
- **Chosen by:** agent

### D21: Every terminal write goes through one styled safe-text form

- **Choice:** A new `safeRuns(text, kind)` in `lib/src/tui/` turns untrusted text into styled runs, and the views take runs, never raw strings. Model text, tool output, result lines, prompt targets, inputs and previews, sensorium text and notices all go through it; the exit printout uses its plain form. The rules:
  - Line feed starts a new visual line in multi-line kinds (output, previews, model text, sensorium). In single-line kinds (a target, a tool argument, a title) it becomes a marker like any control character.
  - Tab becomes spaces to the next multiple of 4 columns in model text, output and previews. In single-line kinds, which include every permission target, tool argument, command and resolved path, a tab is a marker like any other control character, so a path holding a tab never looks like one holding spaces.
  - Every other C0 or C1 control character, DEL, and each lone surrogate becomes a marker: `␛` for ESC, `\u{XXXX}` for the others, U+FFFD for a lone surrogate. A marker is drawn in reverse video, and nothing in the text itself is ever drawn that way, so a literal `\u{1B}` typed by the model looks different from an escaped ESC.
  - The plain form for the exit printout writes markers as `\u{XXXX}` and doubles every literal backslash, so the two cannot be confused there either.

  The line client keeps `modelText` and `exactLines` unchanged. Tests check the bytes the backend emits, not only the runs: OSC 52, CSI clear-screen, a real ESC beside literal `\u{1B}` text, lone surrogates, tabs and a multi-line approval target.
- **Rejected:**
  - Trusting nocterm's text components to neutralise control characters. That is unchecked, and a regression would let untrusted output drive the terminal.
  - Reusing `modelText` and `exactLines`. They differ in how they treat tabs, line feeds and lone surrogates, and neither tells a literal `\u{1B}` apart from an escaped ESC.
- **Reversal cost:** low
- **Important:** yes, T6
- **Chosen by:** agent

### D22: Lone Esc resolves on an injected clock

- **Choice:** An ESC that ends the acquired input waits for the reader's next token (D3). If it is more bytes, the ESC is decoded as the start of a sequence or as Alt plus the next key. If it is `esc-timeout`, which the reader sends after 50 ms on its injected clock with nothing acquired, it is emitted as Esc. A byte that cannot continue a sequence emits Esc at once. With the kitty protocol active, its unambiguous Esc report is used and no wait applies.
- **Rejected:**
  - An escape buffer with no timeout, which leaves Esc pending until the next key.
  - A timer in the decoder. A stalled main isolate can fire it after the continuation was acquired but before it was decoded.
- **Reversal cost:** low
- **Important:** no
- **Chosen by:** agent

### D23: `/sense` shows the cap a step was admitted under

- **Choice:** The step merge that records the admitted sensorium block (`lib/src/loop/driver.dart:856-877`) also records the cap in force, `maxTokens`. `/sense` labels the block with that step and shows `812 / 2000 tokens` from the step's own record. A step recorded before this change has no cap, and shows `812 tokens` alone. `hello.sensorium.maxTokens` describes the current engine's configuration, and `/sense` shows it only as `current cap 1000` when it differs from the step's.
- **Rejected:** Showing the current configuration's cap beside a historical block. After a cap change and a resume, it would show an admission the earlier engine could not have made, such as `1800 / 1000 tokens`.
- **Reversal cost:** low
- **Important:** no
- **Chosen by:** agent

### Decision summary

| # | Decision | Choice | Rejected | Reversal cost | Important | Chosen by |
|---|---|---|---|---|---|---|
| S1 | Alternate screen | Fullscreen nocterm client, transcript printed on exit | Inline renderer | high | yes | user |
| S2 | Input layer | Kehai backend and decoding on unmodified nocterm; paste test is a gate | Upstream PRs; fork | medium | yes | user |
| S3 | RPC v1 additions | Choices incl. allow-session; model and effort switching, additive | Defer | high | yes | user |
| S4 | Mid-turn input | Queue until turn end; Alt+M steers | Queue only | medium | yes | user |
| S5 | Terminals | Windows Terminal, conhost, GNOME Terminal (WSLg), two sizes each | xterm; WT with WSL | low | yes | user |
| S6 | Grant lifetime | Engine run only; calls record the granting call | Rebuilt on resume | medium | yes | user |
| S7 | Grant breadth | bash prefix on simple commands; file tools same path | Directory; whole tool | medium | yes | user |
| S8 | Windows newline | Shift+Enter or Ctrl+J | Alt+Enter | low | yes | user |
| S9 | Result reads | Bounded `result` command | Summary-only cards; client reads files | medium | yes | agent |
| S10 | Client scope | Must-haves plus listed should-haves | Full should-have list | low | yes | agent |
| S11 | Default client | Fullscreen on a terminal; `--line` or non-terminal gives the line client | `--tui` flag | low | yes | agent |
| D1 | Binding start-up | Drive `TerminalBinding` directly | `runApp` | low | yes | agent |
| D2 | Input ownership | Kehai decodes and routes all input; nocterm only renders | nocterm parser and TextField | medium | yes | user |
| D3 | Input path | One VT path; paste only from bracketed markers; the reader owns lone-Esc timing | Record-mode batch heuristic; override | low | yes | agent |
| D4 | POSIX input | Raw stdin read by a `poll` reader isolate, SIGWINCH, SIGINT as Ctrl+C | nocterm StdioBackend; main-isolate stdin | low | no | agent |
| D5 | Client model | Pure model with dispatch and effects; thin views; text-bounded slices | State in widgets | medium | no | agent |
| D6 | Transcript renderer | Lazy list with height cache; one-pass render object on a miss | Render object first | medium | yes | agent |
| D7 | Synchronized output | Off by default; per terminal on evidence | Always on | low | no | agent |
| D8 | Approval prompt | Dock prompt, one row allocation, arming from the first drawn frame, detail view required for a long target, free-text editor, Ctrl+C by layer | Modal overlay | low | yes | agent |
| D9 | Session grants | Reserved before the record, installed on commit after the queue-head cutoff, canonical program and directory checked at launch, match mode recorded, cleared by rewind, no PowerShell bash | PowerShell exact text; tree-rebuilt; config | medium | yes | user |
| D10 | Prompt choices | `choices`, `allow_text` and `grant` in the item; `answer.prefix` | Encoded answer text | high | yes | agent |
| D11 | Live selection | Per-exchange snapshot; model switch only while idle, checked again at submit; reasoning of another model left out; status ordered by selection and offset | Per-step switch; unchecked switch; switch mid-exchange | medium | yes | user |
| D12 | Steering | Reserved, then admitted, then attached by the step record; settled by the writer at open by exchange and id; dropped steers listed until dismissed | Separate steer node; restart step | high | yes | user |
| D13 | Result reads | Raw streaming `readLines` under a tree-checked handle, wire-size cap, off the command loop, 4 at a time in the engine | `readMore` text; client reads files | medium | yes | agent |
| D14 | Client queue | Draft state; pending sends resolved by reply; returned text to the draft only; one 4 MiB budget; earlier runs' steers restored on request | One exchange per message | low | yes | agent |
| D15 | Copy | Win32 clipboard; OSC 52 or wl-copy/xclip; one deadline over the whole operation | OSC 52 only | low | no | agent |
| D16 | Placement | `lib/src/tui`, import-free input dir, nocterm pinned 0.9.0 | Package now | low | yes | user |
| D17 | Week-one experiment | Probe plus gates G1-G5 before features | Measure at the end | low | yes | user |
| D18 | Test tiers | Pure, component, in-process engine, process; benchmark opt-in | PTY end-to-end in CI | low | no | agent |
| D19 | Shutdown and exit | One ordered, idempotent shutdown with a stoppable reader and signal paths; engine diagnostics held and printed after restore; folded printout | Resume hint only | low | yes | agent |
| D20 | History | Run and session prompts only; no file | `history.jsonl` | low | yes | agent |
| D21 | Safe text | One styled `safeRuns` form, markers in reverse video | Trust nocterm; reuse line-client helpers | low | yes | agent |
| D22 | Lone Esc | Resolved by the reader's `esc-timeout` token after 50 ms | No timeout; decoder timer | low | no | agent |
| D23 | `/sense` cap | Cap recorded with the admitted block | Current cap beside a historical block | low | no | agent |

## Assumptions

- **A1:** Windows Terminal and conhost, in VT input mode, mark a paste with bracketed paste sequences, and report Shift on Return through win32-input-mode. Not checked because it needs live consoles. Depends on it: D3, G1, G2, tasks 3.1 to 3.4.
- **A2:** Dart's raw mode on Linux leaves `ISIG` set, so Ctrl+C arrives as `SIGINT` rather than as byte 0x03. Not checked because it needs a terminal run. Depends on it: D4, task 2.6.
- **A3:** conhost prints or mishandles DEC 2026 begin and end sequences. Not checked; it needs conhost. Depends on it: D7, task 3.5.
- **A4:** GNOME Terminal (VTE) and conhost ignore OSC 52. Not checked; it needs those terminals. Depends on it: D15, task 3.5.
- **A5:** nocterm 0.9.0's exported test binding renders a component to an inspectable text buffer without a terminal. Not checked beyond its export list, which is outside this repository. Depends on it: D18, task 1.3.

## Carried constraints

- **C1:** The input decoder under `lib/src/tui/input/` imports no `kehai` library and exposes no Kehai types, so it can be extracted under ADR 0014. Kind: invariant. Destination: ADR 0021.
- **C2:** A paste never writes the system clipboard, and nothing the client forwards to nocterm can reach its paste-to-clipboard or Ctrl+G paths. Kind: invariant. Destination: spec: specs/terminal-input/spec.md → Requirement: Paste arrives as one event.
- **C3:** Session grants live only in engine-run memory, are installed only after the granting record commits, are cleared by a rewind, are matched only where a prompt would otherwise open, and are never offered for `bash` on PowerShell (file-tool grants are offered there). Kind: invariant. Destination: ADR 0020.
- **C4:** An exchange uses one model and effort selection for all of its steps, retries and child launches. `select` affects only later exchanges, and a model switch is accepted only while no exchange runs. Kind: invariant. Destination: ADR 0020.
- **C5:** A steer is delivered exactly when a step's creating record lists it. A queued steer exists only in `meta/requests`. Kind: invariant. Destination: ADR 0020.
- **C6:** On resume, the model falls back to the model of the session's last step, so a selected model carries over only once an exchange ran under it; effort does not carry over. Kind: deliberate gap. Destination: doc comment: lib/src/loop/driver.dart EngineSelection.
- **C7:** `runApp` is not used, because it starts a loopback log server and a debug overlay. Kind: rejected alternative. Destination: doc comment: lib/src/tui/app.dart runTerminalClient.
- **C8:** Paste boundaries come only from bracketed paste markers, never from timing or read batches. Kind: rejected alternative. Destination: spec: specs/terminal-input/spec.md → Requirement: Paste arrives as one event.
- **C9:** Every text written to the terminal passes through `safeRuns`. Kind: invariant. Destination: spec: specs/terminal-client/spec.md → Requirement: Terminal-safe text.
- **C10:** No grant is made through a relayed child prompt; a relay shows `allow` and `deny` only. Kind: invariant. Destination: spec: specs/tool-permissions/spec.md → Requirement: Relayed child prompts stay two-way.
- **C11:** A step's steers are user input and are projected whatever the step's final state, unlike the rest of a failed or cancelled step. Kind: invariant. Destination: ADR 0020.
- **C12:** Only text the user queued with Enter is sent without a key press. The client never resends a send whose outcome it does not know, and refused, dropped or returned text goes to the draft, which is never sent by itself. Kind: invariant. Destination: spec: specs/terminal-client/spec.md → Requirement: Returned text goes to the draft.
- **C13:** A session-granted `bash` call is checked again right before its process starts: the program's and the directory's canonical paths must equal those the permission decision checked. Kind: invariant. Destination: spec: specs/tool-permissions/spec.md → Requirement: Program checked at launch.
- **C14:** A result line longer than the reply cap is cut, and its remainder is not reachable from the client. Kind: deliberate gap. Destination: doc comment: lib/src/results/reader.dart readLines.
- **C15:** A steer reservation is not a queued steer: only an entry whose own admission record was appended can be listed by a step, and a reservation never ends or extends an exchange by itself. Kind: invariant. Destination: spec: specs/turn-steering/spec.md → Requirement: Steer reservation outcomes.
- **C16:** A prompt counts Enter, digits and Esc only when acquired after a frame that drew it, 300 ms after its first drawn frame in the current arming epoch; an allow choice also needs the detail view opened once when the target did not fit, and denying does not. Kind: invariant. Destination: spec: specs/terminal-client/spec.md → Requirement: Prompt arming.
- **C17:** The input reader holds a trailing ESC and counts its 50 ms only while waiting on input, never while waiting for handoff credit. Kind: invariant. Destination: spec: specs/terminal-input/spec.md → Requirement: Reader times a trailing Esc.
- **C18:** The granting `bash` call and its covered calls run through the same checked direct start, bound to the program and directory resolved when the prompt was offered. Kind: invariant. Destination: spec: specs/tool-permissions/spec.md → Requirement: Granting call bound to what was shown.
- **C19:** A `select` reply raises the client's status floor to its own `(selection, offset)`. Kind: invariant. Destination: spec: specs/terminal-client/spec.md → Requirement: Selection counter in the client.
- **C20:** A resync never settles a pending send; only its reply does. Kind: invariant. Destination: spec: specs/terminal-client/spec.md → Requirement: Pending sends.
- **C21:** A `result` reply of an older mirror generation never fills the page cache. Kind: invariant. Destination: spec: specs/terminal-client/spec.md → Requirement: Card output reads.
- **C22:** A clipboard helper start stays owned after a timeout or shutdown until it settles, and a late process is killed unwritten. Kind: invariant. Destination: spec: specs/terminal-client/spec.md → Requirement: Clipboard copies.
- **C23:** The fullscreen client never forwards the engine's standard error to the terminal while the screen is active. Kind: invariant. Destination: spec: specs/terminal-client/spec.md → Requirement: Engine diagnostics in the fullscreen client.
- **C24:** A grant reservation has one owner from allocation to install or release, and a `scope: session` record exists only for an installed grant. Kind: invariant. Destination: spec: specs/tool-permissions/spec.md → Requirement: Grant reservation owner.
- **C25:** A steer's settlement is decided at the writer's queue head right behind its step record, so a stale exchange drops its steers in the same run. Kind: invariant. Destination: spec: specs/turn-steering/spec.md → Requirement: Steers of an exchange that lost ownership.

## Diagrams

### Components (T1)

```mermaid
flowchart LR
  subgraph client["kehai (fullscreen client process)"]
    RD["Input reader isolate<br/>POSIX poll / Win32 console (stop signal),<br/>esc-timeout tokens"] --> DEC["VT decoder<br/>keys, paste, mouse, lone Esc"]
    DEC --> RT["Router<br/>named actions per layer"]
    RT --> M["ClientModel<br/>mirror, transcript, draft, queue,<br/>pending sends, prompts, overlays, scroll"]
    M -->|effects: commands| LINK["EngineLink (stdio NDJSON)"]
    LINK -->|events| M
    M --> SAFE["Safe text forms"]
    SAFE --> V["Views (nocterm components)"]
    V --> NB["nocterm TerminalBinding<br/>layout, paint, diff"]
    NB --> BE["KehaiBackend.writeRaw"]
    BE --> TTY[(terminal)]
    TTY --> RD
    M --> CB["Clipboard route"]
    SD["ClientShutdown"] -.-> RD
    SD -.-> BE
    SD -.-> LINK
  end
  subgraph engine["kehai rpc (engine process)"]
    SRV["RpcServer"] --> DRV["ExchangeDriver<br/>EngineSelection, steers"]
    SRV --> GATE["PermissionGate<br/>SessionGrants"]
    GATE --> BASH["bash tool<br/>direct exec for user/session"]
    DRV --> RB["RequestBuilder<br/>steer projection, reasoning filter"]
    SRV --> RS["readLines"]
    DRV --> W["SessionWriter<br/>admit details, steer-aware recovery"]
    W --> TREE[("session tree / journal")]
  end
  LINK <--> SRV
```

### Steer request lifecycle (T2)

```mermaid
stateDiagram-v2
  [*] --> known: id already in meta/requests
  known --> [*]: reply recorded state / collision
  [*] --> refused: new id, idle / stale / 17th queued
  [*] --> reserved: new id, order taken, queue entry added (synchronous)
  reserved --> refused: duplicate (race) / collision
  reserved --> engine_stopped: append or flush failed (writer broken)
  engine_stopped --> failed: reopen finds the record ("dropped: interrupted")
  engine_stopped --> [*]: reopen finds no record
  reserved --> admitted: admit record appended (kind steer, order)
  admitted --> attached: step creating record lists it
  attached --> completed: complete(request, {step})
  admitted --> failed: exchange ends first ("dropped: <state>")
  admitted --> failed: reopen, no step lists it ("dropped: interrupted")
  attached --> completed: reopen, a step lists it
  completed --> [*]
  failed --> dismissed: dismiss (client)
  dismissed --> [*]
  failed --> [*]
```

### Client queue and pending sends (T2)

```mermaid
stateDiagram-v2
  state "Idle" as I
  state "Running, queue empty" as R0
  state "Running, queue non-empty" as RQ
  state "Steer pending (by id)" as SP
  state "Steering (admitted)" as ST
  I --> R0: Enter submits (pending until reply)
  R0 --> RQ: Enter queues draft
  RQ --> RQ: Enter queues more / Alt+Up pulls back
  RQ --> SP: Alt+M moves queue + draft into one steer
  R0 --> SP: Alt+M sends draft as a steer
  SP --> ST: reply admitted
  SP --> R0: refused (whole payload to draft front, never queue)
  ST --> R0: a step lists it
  ST --> R0: dropped (whole payload to draft front, dismissed)
  note right of SP: Enter after the transfer starts a new queue
  RQ --> I: request completed done → submit queue (if it fits 1 MiB)
  RQ --> I: done but too large → queue to draft front
  RQ --> I: exchange ends otherwise → queue to draft front
  R0 --> I: exchange ends
```

### Steer and select across RPC (T3, T4)

```mermaid
sequenceDiagram
  participant C as Client
  participant S as RpcServer
  participant D as Driver
  participant W as Writer
  C->>S: submit {id r1, text, turn}
  S->>D: admit; ExchangeSelection = holder (medium)
  D->>W: set body/exchanges/x-12
  C->>S: select {effort: high}
  S->>D: holder.effort = high (x-12 keeps medium)
  S-->>C: reply {model, effort: high, status (selection 2, offset)}
  Note over C: floor raised to (2, offset): older statuses dropped
  C->>S: steer {id s1, text, exchange x-12}
  S->>D: s1 unknown; running x-12, 0 queued → order 1
  D->>W: admit(s1, details {kind steer, exchange, text, order 1})
  S-->>C: reply {state: admitted}
  Note over D: step 13 finishes its tool calls
  D->>W: set body/steps/s-14 {..., effort medium, steers [s1]} (commit point)
  D->>W: complete(s1, {step s-14})
  Note over D: x-12 ends done; running flag clears with r1's completion
  C->>S: submit {id r2} → x-15 admitted with effort high
```

### Input data flow (T4)

```mermaid
flowchart TB
  W["Win32 records batch (≤512), VT input mode"] --> CH["characters carried by key records"]
  P["POSIX poll + read on fd 0 (reader isolate)"] --> TK
  CH --> TK["token stream: bytes, esc-timeout (reader clock)"]
  TK --> VD["VT decoder<br/>win32-input-mode, CSI-u, modifyOtherKeys,<br/>legacy, 200~/201~, SGR mouse, lone Esc"]
  VD --> EV["Kehai input events"]
  EV --> R["Router"]
  R -->|never| NOC["nocterm parser / clipboard"]
```

## State & Ownership

| State | Owner (sole writer) | Lifetime | Invalidation / rebuild | Authoritative copy |
|---|---|---|---|---|
| Tree mirror | `ClientModel` from engine events | client run | replaced on `snapshot`, dropped on `resync` | engine session tree |
| Transcript blocks, wrapped lines and height cache | `ClientModel` projection | client run | block marked dirty when its node changes; entry by (key, revision, width) | derived from mirror |
| Result-page cache | `ClientModel` | client run, 64 pages, least recently shown evicted | cleared on resync; replies of an older mirror generation dropped | engine result store |
| Draft, chips, queue, pending sends, answer buffer | `ClientModel` | client run, 4 MiB together | cleared on submit; Alt+M moves queue and draft into one pending send; queue to draft on a non-`done` end or when too large to send; a refused or dropped payload to the draft, in send order | client only (not sent); printed at exit when non-empty |
| Pending send state | `ClientModel`, by request id | until reply and outcome | admission only from the reply; outcome from the mirror, through one idempotent reconciliation | engine `meta/requests` |
| Answer editor | `ClientModel` | one question | the set-aside draft returns on send, refusal, withdraw or Esc | client only |
| Prompt state | `PromptState` in `ClientModel` | client run | `prompt` and `withdraw` events | engine prompt channel |
| `EngineSelection` and its `selection` counter | `RpcServer` `select` handler via driver | engine run | set at startup and by `select` (model only while idle); checked again at each submit; not persisted | engine memory; steps record what was used |
| `ExchangeSelection` | driver at admission | one exchange | never changes | step records |
| Session grants and reservations | `PermissionGate` (`SessionGrants`); reserved when the record is chosen, installed by the commit callback | engine run, at most 256 | released on append failure or cancel; all cleared by a rewind and on exit | engine memory; permission records state each grant in full |
| Steer reservation | driver, in the exchange queue | until its admission outcome | removed on a duplicate or collision; a failed append ends the engine; never listed by a step | none (engine memory) |
| Queued steer | writer `admit` with details | until listed or dropped | completed or dropped by the driver; settled by the writer at a writing open | session tree `meta/requests` |
| Dropped-steer notice | the `dismissed` mark on the request, written by `dismiss` | until dismissed | listed by every client start from the snapshot | session tree `meta/requests` |
| Delivered steer | driver, in the step's creating record | session | removed by rewind with its step | session tree `body/steps` |
| Decoder buffers | decoder | one sequence or paste | cleared at sequence end, paste end, overflow or `esc-timeout` | none |
| Engine diagnostics ring | fullscreen starter | client run, 64 KiB | oldest bytes dropped with a count | engine standard error |

## Failure & Visibility

| Component | Fails / dies mid-operation → | Recovery | Retry safe? | Who finds out |
|---|---|---|---|---|
| Reader isolate (Windows or POSIX) | console handle or read error, isolate dies | `ClientShutdown` runs with `input failed: <error>` | no (input state unknown) | user, on standard error after the screen is restored |
| Decoder | unknown or malformed sequence | dropped; next byte decodes | yes | nobody, by design; probe `keys` logs unknown sequences in the experiment |
| Oversized paste or draft | over 4 MiB | paste discarded whole or input refused, notice | user can paste less | user, dock notice |
| nocterm frame or layout error | exception in a build or paint | zone handler restores the terminal, prints the error, exits 1 | no | user |
| Engine process | exits or sends `fatal` | `ClientShutdown`, transcript printed, exit 1 | no | user |
| Resync | updates dropped | snapshot rebuilds the mirror and transcript; pending sends stay pending until their reply; an exchange end found in the snapshot is handled once | yes | nobody needs to |
| `result` read | refused or failed | card shows `output unavailable: <reason>` | yes, on the next expand | user, on the card |
| `select` | refused (unlisted, other route, compacted under another model, model switch while a turn runs) | selection unchanged, dock notice | yes | user |
| `submit` after a switch | history no longer fits the selected model (after a rewind) | submit refused, nothing admitted, text back in the draft | after selecting another model | user, dock notice |
| `steer` | refused idle, stale, duplicate or full | text back to the draft front, never the queue | yes, by a new Alt+M | user, dock notice |
| Steer delivery | exchange ends first | request `failed` (`dropped: …`), text back in the draft | user resends | user, dock notice; `status` shows it |
| Steer step record | guarded append refused: the exchange is no longer running | queue-head settlements record each listed and each other admitted steer `dropped: stale exchange`; writer stays usable | user resends | user, through the drop notice |
| Granting decision | call cancelled after the gate chose a session grant | reservation released; the cancelled record carries `scope: none, reason: cancelled before the grant was recorded` | n/a | the call's record |
| Steer reservation | admission duplicate or collision | entry removed, nothing listed by a step; an end decision waits for it | yes (new id) | user, the reply |
| Steer admission append | write or flush fails, or the writer is no longer owned | writer `broken`, engine shuts down on the storage error; on the next open a surviving record is `dropped: interrupted`, a missing one never existed | no automatic resend | user: the client's exit printout lists the text as `sent, delivery unknown`; a surviving record is listed behind Alt+U on the next start |
| Pending sends at engine death | no reply before the engine stopped | client exit printout lists each under `sent, delivery unknown (request <id>)`, then the queue and the draft | no automatic resend | user, after the screen is restored |
| Engine dies during steer life | crash | writing open: listed by a step of its exchange → completed, otherwise `dropped: interrupted` | no automatic resend | user, on any later start: `N undelivered steers (Alt+U)` until dismissed |
| Start fails after recovery, before `hello` | crash or startup error | steers already settled stay `failed` and not dismissed | n/a | user, on the next successful start |
| `dismiss` | engine dies before the record | the steer is listed again | yes (idempotent) | user, again on the next start |
| Grant reservation | table full when the record is chosen | call allowed once, `reason: grant table full` | n/a | user, notice; record shows it |
| Grant install | append fails, or the call is cancelled before the writer took the record | reservation released, nothing installed; a cancel after that point leaves the grant installed when the record commits | n/a | as for any failed append; the record shows the grant |
| Session-granted bash | command no longer simple, or program or directory resolves to another canonical path at launch | refused `command is not a simple command`, `program changed since approval` or `directory changed since approval`, nothing started | n/a | model and user, on the card |
| Clipboard helper | never reads its input, or never exits | killed 2 s after the operation started, `copy failed: timed out` | yes | user, notice |
| Clipboard helper start | still starting at the deadline or at shutdown | start kept; a late process is killed unwritten; new copies refused `clipboard helper not responding` meanwhile | yes, once the start settles | user, notice |
| Queue at a `done` end | encoded `submit` over 1 MiB | nothing sent, queue to the draft front, notice | after the user edits it | user, dock notice |
| `result` reads in the engine | 4 running | fifth refused `busy: too many result reads` | yes | client, which keeps 4 in flight anyway |
| Engine standard error | engine writes diagnostics | held in a ring, notice once | n/a | user, after the screen is restored |
| Input reader at shutdown | does not answer `stopped` | 1 s hang guard, `input reader did not stop`, shutdown goes on | n/a | user, after the screen is restored |
| Clipboard | route missing or failing | nothing copied, notice | yes | user |
| Exit printout | standard output closed | printing stops; exit code unchanged | n/a | nobody (the terminal is gone) |

## Resource Bounds

| Queue / buffer / cache / transfer | Bound | At the bound | Timeout | At 10x / 100x |
|---|---|---|---|---|
| Console read batch | 512 records | next batch | none (wait on handle or stop event) | more batches; paste bound applies |
| Reader to client handoff | 4 unacknowledged batches | reader waits; a held trailing ESC stays in the reader and its 50 ms wait does not run | none | stalled client stops input, never buffers |
| Escape sequence buffer | 64 bytes | sequence dropped as unknown | lone Esc: `esc-timeout` from the reader after 50 ms (injected clock) | n/a |
| Paste buffer | 4 MiB | `paste-too-large`, discard to the end marker | none | rejection is the designed outcome |
| Draft, set-aside draft, answer buffer, queue and pending sent text | 4 MiB UTF-8 together, separators counted | input refused, notice | none | same |
| Pending commands | 16 steers and 1 submit | Alt+M or Enter waits with a notice | none | same |
| Encoded `answer` line | 1 MiB (RPC limit) | not sent, answer kept, notice | none | same |
| Encoded `submit` or `steer` line | 1 MiB (RPC limit) | not sent, text kept, notice | none | same |
| Queued steers per exchange | 16 | `too many queued steers` | none | same |
| Session grants | 256 per engine | allowed once, not offered | none | same |
| Transcript blocks | the mirror (as today); layout and paint for visible rows only | lazy list or one-pass render object (D6) | none | 50k and 500k lines: memory grows with the mirror; per-frame work stays viewport-sized; G4 measures 5k with a 2,000-line block |
| Height and wrap cache | one entry per block per current width | cleared on width change; visible rows wrapped first, from the anchor forward; the rest at most 256 KiB of text per frame, resumable inside a block or a physical line; a newer width cancels the pass | none | linear in text, spread over frames; G4 (e) measures repeated resizes and (g) a single 4 MiB line |
| Result pages | 64 cached, 4 reads in flight, reads only for visible cards and one window either side | least recently shown evicted; duplicate reads not sent; queued reads outside the window dropped | none | a resumed session with thousands of cards reads only around the view |
| `result` reads in the engine | 4 running; each holds at most 64 KiB plus one 64 KiB chunk | fifth refused at once | none; cancelled at the next chunk on shutdown | same |
| `result` reply | 400 lines and 64 KiB of encoded JSON | paged; an overlong line cut with `cut: true` | none; runs off the command loop | same |
| Search query | 1 KiB of UTF-8 | refused with a notice | none | same |
| Search matches | 10,000 | `10000+`, scan stops | none | at most 256 KiB of text per slice, resumable inside a block, cancelled by a new query; G4 (f) measures a no-match scan |
| Clipboard operations | 1 running, 1 waiting, 1 helper process at most | a newer copy replaces the waiting one; refused while a late start is outstanding | 2 s from the start of the operation | same |
| Engine diagnostics | 64 KiB ring | oldest bytes dropped, count printed | none | same |
| Compaction detail (`/context`) | the current status only | n/a | none | same |
| Undelivered-steer list | the session's dropped, undismissed steers, from the snapshot | overlay pages; a steer is moved into the draft only if it fits the 4 MiB budget | none | grows with the session, not with the draft |
| Exit printout | 20,000 transcript lines, plus unsent and unknown-delivery text within the 4 MiB budget | earlier lines omitted with a count | none | same |
| Engine output to the client | existing pump thresholds: 1 MiB of queued reliable bytes pauses command reading (backpressure, not a cap on allocation); 16 MiB droppable before a resync | reliable events are never dropped or split; producers already running still add theirs | existing | outstanding reliable output is bounded by its producers: the open prompts (each with its preview, at most 16 MiB for an edit's old content, as today), at most 4 `result` replies of 64 KiB, and one reply per command read before the pause |

## Flow & State Gaps

- **`select` during admission.** The server pauses reading while it handles a command (`lib/src/rpc/server.dart:200-215`), so an exchange sees the selection before or after a switch, never half of one.
- **Steer racing the exchange's end.** Steer admission reserves its queue place synchronously. The end decision continues on an admitted steer, waits on reservations, and closes the exchange to steers only in a synchronous step that finds the queue empty (D12). A steer reserved before that step is settled first; one arriving after it is refused `idle`. A rejected duplicate or collision causes no extra step; a failed append stops the engine. Order at the end: dropped steers settled, end record, request completion, running flag cleared.
- **Steer during a retry wait.** A retry resends the same step with the same steer list. Steers admitted since wait for the next step.
- **Steer admitted while a step is being created.** The driver waits until no reservation is open, then lists the admitted steers in the record it writes; a steer reserved after that is in the next step. A duplicate or failed admission is never listed.
- **Queued submit right after `done`.** The running flag clears with the request completion, before the next command is read (D14), so the queued `submit` is never refused `busy`.
- **Out-of-order events in the client.** A `stream` delta for a turn whose step already committed is ignored. An `update` below the snapshot offset is skipped (existing mirror rule).
- **Resync while sends are pending.** A pending send is resolved only by its reply, which a resync never drops. A snapshot taken before the engine read the command does not show it, and that absence proves nothing, so the send stays pending. After the reply, the request's state comes from the mirror. Scenarios cover a snapshot before admission, after admission but before the reply, after delivery, and after a dropped exchange-end update.
- **Model switch and a running exchange.** `select` with a model is refused while an exchange runs, so a boundary made by that exchange cannot invalidate an accepted switch. A rewind afterwards is caught by the check at submit.
- **Status after a switch.** Each `compaction_status` names its `selection` counter and journal offset; the client applies the greater pair, and applying a `select` reply raises the floor to the reply's pair, so a status for an older selection, or an older offset of the same selection, never replaces a newer one.
- **Alt+M while the exchange ends.** Alt+M empties the queue into the pending steer, so a `done` end that arrives before the steer's reply submits only what was queued after Alt+M, and the refused steer returns whole to the draft.
- **Resync while a prompt is open.** Prompts are reliable events, not tree state. The prompt state survives a resync, and `withdraw` closes it.
- **Restart mid-operation.** The writing open settles steers first (D12). Grants and the live selection are gone (S6, D11). The client starts with an empty queue and an empty draft; undelivered steers from any earlier run are listed behind Alt+U until dismissed.
- **Rewind during a run.** Every session grant is cleared, and pages of the result cache are dropped with the resync.
- **Resize during a paste.** Resize events are queued behind the paste in the reader. The paste completes first.
- **Key typed while a prompt arms.** It is ignored for the prompt (D8) and not delivered to the composer, so it cannot leak into the draft. A key read before the frame that showed the prompt never counts for it, however late it is processed.
- **Exit while a turn runs.** `/quit` runs `ClientShutdown` (D19). Closing the engine's input interrupts the exchange as the line client does today.

## Mechanism Ledger

| Mechanism | Built? | Why (harm nobody catches / expensive later) | Evidence that would change the call |
|---|---|---|---|
| Arming delay on prompts | yes | a key in flight would answer a permission prompt nobody read | none |
| Grant install on record commit | yes | a covered call could run under a grant whose granting decision never reached the tree | none |
| Steer recovery before generic recovery, in the writer | yes | otherwise every crash turns a delivered steer into `effect-uncertain` and a queued one into a silent loss | none |
| Canonical program and directory check at launch | yes | a session-granted command could start a different executable, or run outside the workspace, than the one approved | none |
| Grant reservation before the record | yes | a record could claim a session grant that was never installed | none |
| Selection counter on status | yes | an old exchange's status could show the wrong capacity after a switch | none |
| Reasoning-item filter on a model change | yes | without it any model switch fails or forwards another model's reasoning | a provider that accepts foreign reasoning items |
| Steer reservations with one outcome each | yes | a duplicate or failed admission could reach a step record, or end an exchange early | none |
| `dismiss` and the undelivered-steer list | yes | a start that fails before `hello` would lose the only notice of an undelivered instruction | none |
| Reader-owned lone-Esc timing | yes | a stalled client could split a paste marker and submit a pasted Return | kitty protocol on every qualified terminal |
| Lone-Esc wait | yes | Esc would wait for the next key | kitty protocol on every qualified terminal |
| DEC 2026 frame wrapping | conditional (D7) | tearing would be visible to the user only | G5 observations |
| Handle check in `result` | yes | the client could read any stored result by guessing handles | none |
| Windows record input mode | no | not paste-safe (D3) | none |
| Client history file | no | D20 | owner request with a privacy policy |
| Reconnect to a running engine | no | the client owns its engine child; dropped steers are listed from the tree on the next start | several clients sharing an engine |
| Smooth streaming reveal | no | cosmetic | dogfood reports of choppy text |
| Merged consecutive reads, concise and hidden modes | no | deferred scope (S10) | dogfood noise reports |
| Notifications (BEL, OSC 9) | no | deferred scope (S10) | owner request |

## Risks / Trade-offs

- **[A Windows terminal never delivers bracketed paste]** → G1 is go/no-go; a failure stops the change for the owner before feature work.
- **[Session grants widen autoapproval]** → Grants follow the owner's breadth rule, sit after every refusal, become usable only after the granting record commits, run through direct exec with the approved program checked at launch, die with the run or a rewind, and never match chains, pipes, redirections or substitutions. `bash` on PowerShell gets none.
- **[A model switch drops the old model's reasoning items]** → The new model sees the visible conversation but not the old model's hidden reasoning. This is the cost of switching; a compacted history refuses the switch instead of losing it.
- **[Steering changes the step record and recovery]** → One commit point, writer reopen tests at each record boundary, and an ADR 0020 clause narrowing ADR 0008's recovery rule for steer requests only.
- **[The nocterm pin falls behind upstream fixes]** → The pin is deliberate. A later change bumps it with the G3 probe rerun.
- **[A 5k-line budget miss]** → D6's render object fallback, whose feasibility G3 checks, then an owner decision.
- **[Alternate screen hides native scrollback]** → Exit printout (D19), plus app-owned search and copy.
- **[Kehai cannot run GUI terminals]** → Terminal runs are `[user]` tasks with probe-written evidence (see "Building with Kehai").

## ADRs

- **In force, constraining this change:** 0001, 0002, 0004, 0005, 0007, 0008, 0010, 0011, 0012, 0013, 0014, 0015, 0016.
- **To record during apply:**
  - **0020, RPC v1 additions, live selection, session grants and steering.** Following ADR 0016's narrow-supersession pattern, it names each clause it changes:
    - ADR 0013's "every request of a run uses it unchanged" becomes "every request of an exchange", and `select` joins the precedence, which is unchanged at startup and on resume. Child inheritance becomes the launching exchange's selection.
    - ADR 0008's recovery of every admitted request as `effect-uncertain` gains one exception: steer requests are settled first, by the writing open, from step records of their own exchange.
    - ADR 0015's refusal of incompatible continuity gains one exception: reasoning items of a step recorded under another model are left out rather than forwarded or refused, before the existing checks run (without a boundary also for another provider or route, where nothing is checked today). Compaction items keep the refusal, and a model switch is refused while the selected boundary belongs to another model.
    - Against ADR 0001, the grant table is a run-local capability, not session state; the tree holds the audit record of every grant and every use.
    - Against ADR 0011, it adds the commands, prompt fields and the step `steers` field, and narrows the rule that a failed or cancelled step contributes nothing to later requests: its steers still do.

    Against the main `tool-permissions` requirement that allow rules beyond the built-in list come only from the user configuration file, it names session grants as a separate, run-local source that applies only where a prompt would open, after yolo. It carries C3, C4, C5 and C11. C13 is carried by the `tool-permissions` delta and C14 by a doc comment. The capability deltas change the matching main requirements in `session-tree`, `context-compaction` and `agent-loop`.
  - **0021, the terminal client on nocterm.** Alternate screen, Kehai-owned input over an unmodified nocterm, binding without `runApp`, paste boundaries from markers only, safe text at every write, renderer fallback rule, supported terminals. Supplements ADR 0004. Carries C1, C8 and C9.

## Building with Kehai

This change is built by Kehai (M2 rule). Steps a Kehai session cannot do today, and how the tasks cover them:

- **Operating GUI terminals.** Kehai cannot open Windows Terminal, conhost or GNOME Terminal, resize them, paste into them or look at them. Every terminal run is a `[user]` task: the owner runs `tool/tui_probe.dart` there, the probe writes the evidence file, and Kehai commits and reads it.
- **Judging the screen visually.** There is no screenshot tool. Views are checked by component tests on text buffers. The usability pass is a `[user]` task, and the drawings in `design/screens.html` are the visual reference.
- **Release AOT builds.** `dart compile exe` runs through `bash`. The G4 benchmark with the null sink runs headless, so Kehai can run it and write the evidence file.
- **WSLg setup.** Installing GNOME Terminal (`apt`) is an owner step before the GNOME Terminal runs.
- **Testing the steer chord in Kehai itself.** The building session runs on the line client until this change ships. The fullscreen client is dogfooded in the `[user]` usability task, not by the build session.

## Open Questions

None that change what gets built. The owner settled the scope questions on 2026-12-19 (S1 to S8). The remaining unknowns are the measured gates G1 to G5, which have defined outcomes.
