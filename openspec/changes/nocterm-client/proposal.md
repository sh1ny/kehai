# Proposal

## Why

M2 (Dogfood-driven perception and client) needs a usable native terminal client. The line client cannot take a multi-line paste: on the Windows console a pasted newline is Enter, and the client submits at the first one. It also has no way to steer a running turn, no "allow for this session" answer, and no view of what the agent was shown (`/sense`).

This change is roadmap entry 4, `nocterm-client`. It advances two agent-verified exit criteria:

- "A 5k-line transcript meets the renderer budget/fallback experiment"
- "The nocterm client supports `/sense`, explicit multi-line input and multi-line paste without submitting at the first newline"

It also assigns "allow for this session" from the M2 friction ledger and reconciles live configuration with ADR 0013. The criterion's interactive-usability part is user-verified. Tasks check it with `[user]` tasks: the paste and newline gates on the three qualification terminals, and a usability pass at the end.

## What Changes

- **Week-one renderer and input experiment** before any client feature work. It has go/no-go gates:
  - multi-line paste on Windows Terminal, conhost and GNOME Terminal (WSLg), each at two declared sizes
  - newline and steer chords
  - nocterm started without `runApp`
  - the release/AOT 5k-line measurement with p95 redraw ≤16 ms and append ≤1.5 ms (raised from 1 ms by the owner after the first run measured 1.20 ms)

  A missed renderer budget switches the transcript to a one-pass render object inside nocterm. A failed paste gate stops the change and goes to the owner.
- **Fullscreen terminal client on nocterm** (alternate screen):
  - a transcript window built from the session tree, with folded tool cards and Ctrl+O to unfold them
  - a docked composer, working row, approval prompt and status line
  - app-owned scroll, search and copy
  - a layered Esc
  - `/sense`, `/model`, `/effort`, `/help` and `/quit`
  - the transcript printed to the normal screen on exit

  `kehai` starts it when standard input and output are terminals. `kehai --line` keeps the line client.
- **Kehai input layer over unmodified nocterm.** Kehai has its own terminal backend and decoding: key events with modifiers, real paste events, and batched Windows console reads. The composer is multi-line: Enter submits, Shift+Enter and Ctrl+J insert a newline, a paste never submits, and a large paste shows as a chip.
- **RPC v1 additive fields and commands:**
  - permission prompts carry their choices, including "allow for this session"
  - `select` switches model and effort for the next exchange
  - `steer` sends text into the running exchange, and `dismiss` marks a dropped steer as seen
  - `result` reads a bounded slice of a call's result for tool cards
  - `hello` adds the current effort, the available models, the effort vocabulary and the current sensorium cap; each step also records the cap its sensorium block was admitted under
- **Session grants.** "Allow for this session" lasts for the engine run:
  - for `bash` on a POSIX shell: a command prefix the user picks, matched only against single simple commands; PowerShell sessions get no session grant, because Kehai cannot prove a PowerShell command is simple
  - for file tools: the same tool on the same resolved path

  Credential refusal, hooks, built-in rules, user rules, `--yolo` and deny answers keep their order and meaning: a grant applies only where a prompt would open.
- **Turn steering in the engine.** A steer is admitted and recorded in `meta/requests`, then attached as user input to the next step of the running exchange, in the record that creates that step. If the exchange ends without delivering it, or loses ownership through a rewind, it is recorded as dropped in the same run and returned to the client's draft. A dropped steer stays listed in the session until a client dismisses it, so a crash or failed restart cannot hide it.
- **Live model and effort selection.** A switch takes effect at the next exchange admission. Every step, retry and child launch inside an exchange uses the selection that exchange was admitted with. Resume keeps ADR 0013's start-up rule. A model switch is refused when the history is compacted under another model; otherwise the old model's opaque reasoning items are left out of later requests.

## Capabilities

### New Capabilities
- `terminal-client`: the fullscreen client: layout, tree-driven transcript and tool cards, scrolling, search and copy, the approval dock, the queue and steer controls, slash commands including `/sense`, the status line, and exit behaviour.
- `terminal-input`: terminal input decoding and the multi-line composer: key events with modifiers, paste events on Windows and POSIX terminals, newline and submit chords, paste chips and bounds.
- `turn-steering`: admission, recording, delivery and dropping of steering messages for a running exchange.

### Modified Capabilities
- `engine-rpc`: new commands (`select`, `steer`, `result`, `dismiss`), prompt choices, and new `hello` fields, all additive to protocol v1.
- `tool-permissions`: the "allow for this session" answer and session grants.
- `reasoning-effort`: resolution moves from once per engine run to once per exchange admission. Children inherit the launching exchange's selection.
- `line-client`: `kehai` starts the line client only with `--line` or when standard input or output is not a terminal.
- `agent-loop`: a queued steer keeps an exchange going; requests send steers of any step and leave out reasoning items from another model.
- `session-tree`: the writing open settles steer requests from step records before the generic recovery.
- `context-compaction`: a suffix reasoning item from another model of the same route is left out rather than stopping the request.
- `result-store`: an RPC `result` reply may cut one overlong line, marked `cut: true`, a narrow exception to the rule that only the projection composer cuts result bytes; stored bytes and model-facing composition are unchanged.

## Impact

- New code under `lib/src/tui/`: the backend, the input decoders, the client model, the views and the experiment harness. The decoders import no `kehai` library, so they can become a package under ADR 0014 when a consumer needs one.
- Engine changes in `lib/src/rpc/protocol.dart`, `lib/src/rpc/server.dart`, `lib/src/loop/driver.dart`, `lib/src/loop/request_builder.dart`, `lib/src/session/writer.dart`, `lib/src/permissions/gate.dart`, `lib/src/tools/bash.dart`, `lib/src/tools/ask.dart`, `lib/src/results/reader.dart` and the child launch path. Step records gain an optional `steers` list and the sensorium cap, and the journal format stays v1.
- New dependency: `nocterm` 0.9.0 (MIT), pinned exactly. No pub advisories were listed for it or its dependencies on 2026-12-19.
- Two new ADRs:
  - 0020: RPC v1 additions, live selection, session grants and steering
  - 0021: the terminal client's architecture on nocterm
- The CLI default changes: `kehai` on a terminal opens the fullscreen client.
- Branch gate: the Specwright branch check refused to start this change because the workspace was already on `feat/nocterm-client`, not on main. It was checked by hand on 2026-12-19: the tree was clean and the branch head was `origin/main` (`333303a`), with no archived change of this name. Planning continued on that branch.

## Decision Making

DECISION_MAKING: autonomous
- **Source:** setting. The owner settled S1 to S8 in the planning brief and in answers on 2026-12-19.

### S1: Alternate screen

- **Choice:** A fullscreen client on nocterm's alternate screen: a transcript window, a docked input and status, app-owned scroll, search and copy, and the transcript printed to the normal screen on exit.
- **Rejected:** An inline renderer that writes to native scrollback. It needs a renderer outside nocterm, which ADR 0004 does not foresee.
- **Reversal cost:** high
- **Important:** yes, it changes what users see
- **Chosen by:** user

### S2: Kehai input layer on unmodified nocterm

- **Choice:** Kehai owns the terminal backend and input decoding: Windows modifiers, real paste events and batched console reads. nocterm stays unmodified, with no fork and no upstream pull requests. The input code becomes its own package only when a consuming change needs it (ADR 0014). The Windows multi-line paste test is a go/no-go gate of the week-one experiment.
- **Rejected:** Upstream pull requests to nocterm, because the timing and the result are not in Kehai's control. A fork, because Kehai would own a framework.
- **Reversal cost:** medium
- **Important:** yes, it binds future changes
- **Chosen by:** user

### S3: RPC v1 additions now

- **Choice:** Add approval choices, including "allow for this session", and model and effort switching to RPC v1 in this change, additively. Keep the deny policy and ADR 0013's resolved effort and child inheritance, reconciled in the design.
- **Rejected:** Deferring them to a later entry, which leaves the client read-only for model, effort and session approval through M2.
- **Reversal cost:** high
- **Important:** yes, it binds future changes
- **Chosen by:** user

### S4: Mid-turn input queues; Alt+M steers

- **Choice:** Input typed during a turn queues in the client until the turn ends. Alt+M sends it now to steer the running turn, which is an engine change.
- **Rejected:** Queue only, with no steering. That needs no engine change but cannot correct a running turn.
- **Reversal cost:** medium
- **Important:** yes, it changes what users see
- **Chosen by:** user

### S5: Qualification terminals

- **Choice:** Windows Terminal, the classic Windows console (conhost) and GNOME Terminal under WSLg, each at two declared sizes, for the 5k-line measurement and the paste test.
- **Rejected:** xterm, which is less common. Windows Terminal with a WSL shell, which repeats the Windows emulator.
- **Reversal cost:** low
- **Important:** yes, it changes what users see
- **Chosen by:** user

### S6: Session grant lifetime

- **Choice:** A grant lasts for the engine run. A restart or resume asks again. Each call it allows records the call whose answer granted it.
- **Rejected:** Grants rebuilt from the tree on resume, which silently restores approvals in a later run.
- **Reversal cost:** medium
- **Important:** yes, it binds future changes
- **Chosen by:** user

### S7: Session grant breadth

- **Choice:**
  - For `bash`: a command prefix, such as `dart test` covering `dart test a.dart`. It is matched only against a single simple command, never across chained or mixed commands (`&&`, `;`, `|`, substitutions, redirections).
  - For `read`, `write`, `edit`, `grep`, `find` and `ls`: the same tool on the same resolved path.
  - Credential refusal, hooks and deny rules still run first.

  The design settles how the prefix is chosen and shown.
- **Rejected:** The same tool anywhere under a directory, or the whole tool for the session. Both are broader than the answer the user gave.
- **Reversal cost:** medium
- **Important:** yes, it changes what users see
- **Chosen by:** user

### S8: Newline keys on Windows

- **Choice:** Shift+Enter or Ctrl+J insert a newline on Windows, because Windows Terminal and conhost take Alt+Enter for fullscreen. Alt+Enter also inserts a newline where it arrives.
- **Rejected:** Alt+Enter as the documented Windows newline key.
- **Reversal cost:** low
- **Important:** yes, it changes what users see
- **Chosen by:** user

### S9: Result reads for tool cards

- **Choice:** Add a bounded `result` read command, so folded cards show an output tail and unfolded cards page the output. The client reads output only through the engine.
- **Rejected:**
  - Cards that show only the envelope summary, which leaves "Ctrl+O expands" with nothing to show.
  - The client reading the session's result files directly, which breaks the thin-client rule (ADR 0004).
- **Reversal cost:** medium
- **Important:** yes, it binds future changes (an RPC command beyond the owner's list)
- **Chosen by:** agent

### S10: Client scope for M2

- **Choice:** The must-haves of the UX study, plus slash-command completion, `/help`, draft history recall, transcript search, copy, a status line with drop order and a per-answer usage footer.
- **Deferred to M3 or later:** merged reads, concise and hidden tool modes, smooth streaming reveal, notifications, `@path` completion, the external editor, a keybinding file, Vim mode, themes beyond dark and light, `/sense refresh`, and session and rewind pickers.
- **Rejected:** The full "should have" list, which does not fit one bounded PR.
- **Reversal cost:** low
- **Important:** yes, it changes what users see
- **Chosen by:** agent

### S11: Default client

- **Choice:** `kehai` opens the fullscreen client when standard input and output are both terminals. `kehai --line`, or a non-terminal input or output, runs the line client.
- **Rejected:** Keeping the line client as the default behind a `--tui` flag, which hides the M2 client from daily use.
- **Reversal cost:** low
- **Important:** yes, it changes what users see
- **Chosen by:** agent
