# Spec Delta

## Purpose

The fullscreen terminal client for Kehai: a transcript built from the session tree, a docked composer, approvals and status, plus `/sense`, steering and model and effort switching. It is a thin client over `kehai rpc` v1 and keeps no conversation state of its own.

## ADDED Requirements

### Requirement: Fullscreen client start
`kehai` SHALL start the fullscreen client when standard input and standard output are both terminals and `--line` is not given. Otherwise it SHALL start the line client. The fullscreen client SHALL start `kehai rpc` as a child with the same options, as the line client does.

#### Scenario: Terminal start
- **WHEN** the user runs `kehai --model gpt-6.1-sol` in a terminal
- **THEN** the alternate screen opens with an empty transcript, the composer focused, and a status line naming `gpt-6.1-sol`

#### Scenario: Output redirected
- **WHEN** the user runs `kehai > out.txt`
- **THEN** the line client runs and no alternate-screen sequence is written

#### Scenario: Engine fails at start
- **WHEN** the engine sends `fatal` before `hello`
- **THEN** the client leaves the alternate screen, prints the `fatal` message to standard error, and exits 1

### Requirement: Terminal-safe text
Every text the client writes to the terminal, in the transcript, cards, prompts, `/sense` and notices, SHALL pass through one safe-text form, and reach the renderer only as its styled runs. Every control character other than tab and line feed, DEL and each lone surrogate becomes a marker: `␛` for ESC, `\u{XXXX}` for the others, U+FFFD for a lone surrogate. Markers are drawn in reverse video, and source text never is.

#### Scenario: Escape sequence in tool output
- **WHEN** a card's output line holds `ESC]52;c;...BEL` and `ESC[2J`
- **THEN** the card shows `␛` markers in reverse video, and the bytes the backend emits contain neither sequence from the output

#### Scenario: Literal escape notation
- **WHEN** model text holds a real ESC followed by the six characters `\u{1B}`
- **THEN** the emitted frame draws the ESC as `␛` in reverse video and the six characters in the normal style

#### Scenario: Invalid surrogate
- **WHEN** a result line holds an unpaired UTF-16 surrogate
- **THEN** it is shown as a visible escape and the frame is written

### Requirement: Tabs in safe text
A tab SHALL become spaces to the next multiple of 4 columns in model text, output and previews, and a marker in single-line text, which includes every permission target, tool argument, command and resolved path.

#### Scenario: Tab in an approval target
- **WHEN** two `write` prompts target `lib/a<TAB>b.dart` and `lib/a    b.dart`, the first with a literal tab
- **THEN** in the dock and in the detail view the first shows a reverse-video `\u{0009}` marker and the second shows four spaces

### Requirement: Line feeds in safe text
A line feed SHALL start a new line only in multi-line text (output, previews, model text, sensorium); in single-line text (a target, a tool argument, a title) it SHALL be a marker.

#### Scenario: Line feed in a target
- **WHEN** a `bash` prompt's command holds a line feed
- **THEN** the prompt's target row shows a marker in its place, not a second row that could pass for another field

### Requirement: Safe text in the exit printout
The exit printout SHALL write markers as `\u{XXXX}` and double every literal backslash.

#### Scenario: Literal escape in the printout
- **WHEN** the exit printout holds a real ESC and the literal text `\u{1B}`
- **THEN** the printout has `\u{001B}` for the ESC and `\\u{1B}` for the literal text

### Requirement: Screen layout
The screen SHALL have a transcript window on top and a dock at the bottom. From top to bottom the dock holds the queued messages, the working row (while a turn runs), the open prompt, the composer and one status line. The composer SHALL keep its row position while the transcript changes.

#### Scenario: Running turn
- **WHEN** a turn is running with one queued message and no open prompt
- **THEN** the dock shows, in order, one queued row, the working row with the elapsed time and `Esc to stop`, the composer, and the status line

#### Scenario: Small window
- **WHEN** the terminal is 60 columns by 12 rows, no turn runs, and a prompt with a 6-row preview is open
- **THEN** the dock keeps the status line and one composer row, the prompt keeps its title and its choices and folds the rest of its preview behind `+N rows (Ctrl+O)`, and the transcript window keeps 2 rows

### Requirement: Dock limits
One row allocation SHALL first reserve the status line, the working row while a turn runs, one composer row and two transcript rows, and, while a prompt is open, its title, one choice row, one queue row when messages are queued, and one target row. No number of choices SHALL take a reserved row.

#### Scenario: Long target at the minimum size
- **WHEN** a `write` prompt's resolved path takes 9 rows at 60×12
- **THEN** the prompt shows the target's first rows and `target continues (Ctrl+O)`, its choices stay visible, choosing an allow choice does nothing until the detail view has been opened once, and Esc denies after the arming delay

#### Scenario: Everything at once at the minimum size
- **WHEN** at 60×12 a turn runs, 5 messages are queued, the draft has 6 lines, and a `bash` prompt whose command takes 9 rows is open
- **THEN** the screen shows the status line, the working row, one composer row, 2 transcript rows, the prompt title and its choices on one line, one row `5 queued`, and 4 rows of the target ending in `target continues (Ctrl+O)`

### Requirement: Dock growth order
Rows left after the reservations SHALL go, in order, to the prompt's target and preview, then to more choice rows (choices go on one line when they fit, otherwise scroll with the selection), then while no prompt is open to the queue (up to 3 rows and `+N queued`) and to the composer (up to a third of the rows), and the rest to the transcript.

#### Scenario: Target gets the spare rows
- **WHEN** at 60×12 no turn runs, nothing is queued, and a `write` prompt with a 20-line preview is open
- **THEN** the prompt's title and choices take 2 rows, its target and preview take 6 rows ending in `+N rows (Ctrl+O)`, and the transcript keeps 2 rows

#### Scenario: Ten choices with a turn running and a queue
- **WHEN** at 60×12 a turn runs, 2 messages are queued, and a question with 10 choices and a one-row title text is open
- **THEN** the screen keeps the status line, the working row, one composer row, 2 transcript rows, the title, one row `2 queued` and one target row, and the choices get the 4 rows left and scroll with the selection

#### Scenario: Ten choices at the minimum size
- **WHEN** a question with 10 choices is open at 60×12
- **THEN** the title and a scrolling window of choices are drawn, and moving the selection past the last visible choice scrolls the list

### Requirement: Minimum window
The minimum supported window SHALL be 60 columns by 12 rows. Below it the client SHALL draw only `window too small (60×12 minimum)` and the status line, and act only on Ctrl+C and resizes.

#### Scenario: Window too small
- **WHEN** the terminal is resized to 50×10
- **THEN** the screen shows `window too small (60×12 minimum)` and the status line, and keys other than Ctrl+C do nothing

### Requirement: Queue and composer rows
The queue SHALL show at most 3 rows and `+N queued`, and one row `N queued` while a prompt is open. The composer SHALL grow to at most a third of the rows while no prompt is open, and scroll inside.

#### Scenario: Many queued messages
- **WHEN** 7 messages are queued at 60×12
- **THEN** the queue shows 3 rows and `+4 queued`

### Requirement: Transcript from the tree
The transcript SHALL show, in tree order, one block per exchange prompt, per steer listed on a step (marked as a steer to that step), per step's text and per call, built only from `snapshot`, `update` and `stream` events. A block SHALL be active while its node is `running` and settled once its state is terminal. Streamed text SHALL be replaced by the step's committed output when it arrives.

#### Scenario: Step commits after streaming
- **WHEN** a step streams `Hel`, `lo` and commits output text `Hello`
- **THEN** the step block shows `Hello` once and is marked settled

#### Scenario: Steer block
- **WHEN** step `s-00000014` is created listing steer text `use the fake clock`
- **THEN** a block `you (steer, step 14)` with that text shows before step 14's text

#### Scenario: Resync mid-stream
- **WHEN** a `resync` and `snapshot` arrive while a step is streaming
- **THEN** the transcript is rebuilt from the snapshot, and the block shows the committed text once it arrives, with no duplicated text

#### Scenario: Rewind
- **WHEN** the engine sends `resync` after a rewind that removed the last two exchanges
- **THEN** their blocks are gone from the transcript after the snapshot

### Requirement: Tool cards
Each call SHALL show as a card. The head shows the tool and its main argument. The foot shows the status and the summary, and an elapsed time only when this client saw the call start and end; a card rebuilt from a snapshot shows no time. Folded, a card SHALL show at most the last 4 lines of output and a `+N lines (Ctrl+O)` hint. With no prompt open, Ctrl+O SHALL toggle all cards between folded and unfolded.

#### Scenario: Folded bash card
- **WHEN** a `bash` call `dart test` settles `ok` with 120 output lines
- **THEN** its card shows `bash`, `dart test`, the last 4 output lines, `+116 lines (Ctrl+O)`, `ok` and its summary

#### Scenario: Running card
- **WHEN** a `bash` call is running
- **THEN** its foot shows `running` and no elapsed time; the working row carries the turn's time

#### Scenario: Card from a snapshot
- **WHEN** the client starts on a resumed session whose calls settled before it started
- **THEN** their cards show status and summary and no elapsed time

### Requirement: Card output reads
Card output SHALL be read only through `result`: the folded tail and, for unfolded cards, pages of 40 lines on demand. The client SHALL keep at most 4 `result` reads in flight and at most 64 fetched pages, evicting the least recently shown. Each read SHALL carry the mirror generation, which a resync raises, and a reply for an older generation SHALL be dropped. A line returned with `cut: true` SHALL show `line cut at 64 KiB` under it.

#### Scenario: Result read fails
- **WHEN** the `result` read for a card is refused
- **THEN** the card shows its head and foot and the line `output unavailable: <reason>`, and the rest of the transcript is unaffected

#### Scenario: Reply after a resync
- **WHEN** a `result` reply sent before a resync arrives after the snapshot
- **THEN** it is dropped, and the card reads its output again

#### Scenario: Overlong line
- **WHEN** an unfolded card's page holds a line returned with `cut: true`
- **THEN** the card shows the start of the line and `line cut at 64 KiB` under it

#### Scenario: Call without a result
- **WHEN** a call settles `failed` with reason `storage: disk full` and no result reference
- **THEN** the card shows `failed` and the reason, and no `result` read is sent

### Requirement: Card reads around the view
The client SHALL send `result` reads only for cards in the visible window and one window above and below it, visible cards first. A read already queued or in flight for the same generation, handle and range SHALL NOT be sent again, and a queued read whose card has left that range SHALL be dropped before it is sent.

#### Scenario: Large resumed session
- **WHEN** the client starts on a session with 2,000 settled cards, and the reads are held at a test gate
- **THEN** reads are queued only for cards within one window of the view, the 4 in flight are for visible cards, and scrolling away drops the queued reads that left the range

### Requirement: App-owned scrolling
The transcript window SHALL follow the end while the user has not scrolled. PgUp, PgDn, Ctrl+Up, Ctrl+Down, Ctrl+Home, Ctrl+End and the mouse wheel SHALL scroll it. When scrolled up, arriving output SHALL NOT move the visible rows, and a `N lines below` marker SHALL count the rows below the last visible row. Ctrl+End or scrolling to the end SHALL resume following.

#### Scenario: Output while scrolled up
- **WHEN** the user scrolls up 40 lines from the end and the running step adds 10 lines
- **THEN** the visible rows are unchanged and the marker reads `50 lines below`

#### Scenario: Resize while scrolled
- **WHEN** the terminal width changes while scrolled up
- **THEN** the block that held the top visible row is still at the top after rewrapping, the visible blocks are rewrapped in the next frame, and the rest are rewrapped in slices of at most 256 KiB of text per frame, resuming inside a larger block

#### Scenario: Resizes in a row
- **WHEN** the width changes three times before the first rewrap pass has finished
- **THEN** the passes for the first two widths stop, none of their wrapped lines are cached, and the view stays anchored to the same block

### Requirement: Bounded work in a visible frame
A frame SHALL process at most 256 KiB of text for visible rows; rows it did not reach show `…` and are filled in by later frames. A grapheme cluster SHALL be capped at 32 code points, and each code point past the cap starts its own cluster, drawn as a marker when it has no width.

#### Scenario: Combining marks in one cluster
- **WHEN** a block holds one base character followed by 1 MiB of combining marks and is scrolled into view
- **THEN** every frame processes at most 256 KiB, the marks past the 32nd are drawn as markers, and the view fills over several frames

### Requirement: Transcript search and copy
Alt+/ SHALL open a search bar over the transcript text without changing the draft. Enter and Shift+Enter move to the next and previous match, and Esc closes it and restores the previous scroll position. The search SHALL stop at 10,000 matches and show `10000+`. Dragging with the mouse in the transcript SHALL select text, and releasing the button SHALL copy it to the system clipboard and show `copied <n> characters`.

#### Scenario: Search
- **WHEN** the user opens search and types `exit 1` and two blocks contain it
- **THEN** the window scrolls to the first match, the bar shows `1/2`, and Enter moves to the second

### Requirement: Search work per frame
The search SHALL scan at most 256 KiB of transcript text per frame, resuming inside a larger block, and cancel the scan when the query changes or the bar closes.

#### Scenario: Query changes during a scan
- **WHEN** the user types another character while a search scan is in progress
- **THEN** the old scan stops and a new one starts for the new query

#### Scenario: Search in one large block
- **WHEN** the user searches for a word that is not in a transcript holding one 2,000-line block of 1 MiB
- **THEN** each frame scans at most 256 KiB, and the scan finishes over several frames with `0 matches`

### Requirement: Search query size
A search query SHALL be at most 1 KiB of UTF-8; a longer one is refused with `search text too long (limit 1 KiB)`. Each slice after the first SHALL restart at most the query's byte length minus one before the previous slice ended, on a character boundary, so every slice advances.

#### Scenario: Multibyte match across a slice boundary
- **WHEN** the query is `größe` and one occurrence starts 2 bytes before a slice boundary
- **THEN** it is found once, and the next slice ends at least 255 KiB after the previous one

### Requirement: Clipboard copies
At most one clipboard copy SHALL run and one wait; a newer copy replaces the waiting one. A copy's 2 s deadline SHALL start when the operation starts and cover starting the helper, writing its input, closing it and its exit; on the deadline the helper is killed with the notice `copy failed: timed out`. Shutdown SHALL kill a running helper and drop the waiting copy.

#### Scenario: Copy unavailable
- **WHEN** no clipboard route is available on the platform
- **THEN** nothing is copied and the dock shows `copy unavailable: hold Shift while selecting to use the terminal's own selection`

#### Scenario: Clipboard helper hangs
- **WHEN** `xclip` reads its input and has not exited 2 s after the copy started
- **THEN** it is killed, nothing more waits on it, and the dock shows `copy failed: timed out`

#### Scenario: Helper starts after the deadline
- **WHEN** starting `xclip` takes 3 s, so the deadline passes before the process exists, and the user asks for another copy at 2.5 s
- **THEN** the first copy shows `copy failed: timed out`, the second shows `copy failed: clipboard helper not responding`, and when the late process appears it is killed without any input written

#### Scenario: Helper never reads its input
- **WHEN** a helper starts and never reads its standard input, and a 3 MiB copy fills the pipe
- **THEN** 2 s after the copy started the helper is killed, the write is abandoned, the dock shows `copy failed: timed out`, and the next copy can run

### Requirement: Clipboard start at shutdown
When shutdown starts while a clipboard helper is still being started, the process SHALL be killed when it appears and never written to, and shutdown waits for the start to settle with a 1 s hang guard, noting `clipboard helper start did not finish` when it fires.

#### Scenario: Shutdown during a slow start
- **WHEN** the user quits while starting `xclip` takes 500 ms
- **THEN** the terminal is restored, the `xclip` process is killed when it appears with no input written, and the exit code is unaffected

### Requirement: Layered Esc
Esc SHALL close the innermost open layer, in order: the completion popup, an overlay (`/sense`, help, search, picker, prompt detail), an open permission prompt (answering `deny`), then the running turn (sending `interrupt`). It SHALL do one of these per press. With none open and no turn running, Esc SHALL do nothing.

#### Scenario: Overlay over a running turn
- **WHEN** `/sense` is open while a turn runs and the user presses Esc twice
- **THEN** the first press closes `/sense`, and the second sends `interrupt`

#### Scenario: Permission prompt open
- **WHEN** a permission prompt is open and the user presses Esc
- **THEN** `answer` `deny` is sent for it and no `interrupt` is sent

### Requirement: Ctrl+C by layer
Ctrl+C SHALL act on the first of these that applies: close an open overlay; clear a non-empty typed answer; clear a non-empty draft, which the next Up restores; send `interrupt` while a turn runs; otherwise show `Ctrl+D or /quit exits`. Ctrl+C SHALL NOT answer a prompt.

#### Scenario: Ctrl+C with a prompt open
- **WHEN** a permission prompt is open during a turn, the draft is empty, and the user presses Ctrl+C
- **THEN** `interrupt` is sent and no `answer` is sent

#### Scenario: Ctrl+C with a draft during a turn
- **WHEN** a turn runs and the draft holds `half written`
- **THEN** Ctrl+C clears the draft and sends nothing, and a second Ctrl+C sends `interrupt`

#### Scenario: Ctrl+C idle
- **WHEN** no turn runs and the draft is empty
- **THEN** Ctrl+C sends nothing and the dock shows `Ctrl+D or /quit exits`

### Requirement: Esc on a question
Esc SHALL NOT answer an open question: the press goes to the running turn. While the composer edits a question's typed answer, Esc leaves the answer editor and restores the set-aside draft first.

#### Scenario: Question open
- **WHEN** a free-text question is open during a turn and the user presses Esc
- **THEN** no `answer` is sent and `interrupt` is sent

### Requirement: Approval prompt in the dock
The active prompt SHALL show in the dock with its kind, tool and resolved target, its input or preview, and the choices the engine sent. Arrows and Enter, or the choice's number, select a choice. Further prompts SHALL wait behind the active one, as the line client does.

#### Scenario: Allow for this session with a prefix
- **WHEN** a `bash` prompt for `dart test test/a_test.dart` is open and the user selects `allow for this session`
- **THEN** the prompt shows the proposed prefix `dart test` and the commands it would cover, Right lengthens it by one word up to the whole command, Left shortens it back to no less than the proposal, and Enter sends `answer` `allow-session` with that prefix

#### Scenario: Refused answer
- **WHEN** the engine refuses an answer
- **THEN** the refusal shows in the prompt and the prompt stays active

### Requirement: Prompt arming
Enter, number keys and Esc SHALL count for a prompt only when acquired after a frame that drew it and at least 300 ms after the first such frame in the current arming epoch, measured on the injected clock both isolates read. A prompt that becomes active after waiting behind another starts its own delay at its own first frame. An overlay over the prompt disarms it, and closing the overlay starts the delay again.

#### Scenario: Arming delay
- **WHEN** a frame draws a new prompt and Enter arrives 100 ms later on the client clock
- **THEN** no answer is sent, and an Enter at 300 ms or later sends the selected choice

#### Scenario: Key read before the prompt was drawn
- **WHEN** Enter is read while the frame showing the prompt is delayed, and processed 400 ms after the prompt became active
- **THEN** no answer is sent, because no frame had drawn the prompt when the key was read

#### Scenario: Second prompt
- **WHEN** the first prompt is answered and a waiting prompt becomes active
- **THEN** its own delay starts at the first frame that draws it

#### Scenario: Overlay over the prompt
- **WHEN** the user opens the detail view, closes it, and presses Enter 100 ms later
- **THEN** no answer is sent

### Requirement: Arming evidence from the reader
The frame loop SHALL send the input reader each drawn frame's sequence number, and the reader SHALL stamp each batch with the last sequence it had received and the acquisition time. A key SHALL take the stamp of the batch holding its first byte. Opening an overlay over a prompt SHALL start a new arming epoch.

#### Scenario: Main isolate stalled when Enter arrives
- **WHEN** the reader acquires Enter 100 ms after the prompt's first drawn frame and the main isolate processes it 500 ms later
- **THEN** no answer is sent, because the key's acquisition time is under 300 ms after that frame

#### Scenario: Key split across reads at the boundary
- **WHEN** the first byte of a win32-input-mode Enter is acquired 290 ms after the prompt's first frame and its last byte at 310 ms
- **THEN** no answer is sent

#### Scenario: Key acquired before the overlay closed
- **WHEN** the user closes the detail view and a digit is acquired before the reader has heard of the next frame that draws the prompt
- **THEN** the digit does not count for the prompt

### Requirement: Inspection before allowing a long target
When a prompt's target did not fit its rows, choosing an allow choice SHALL do nothing until the detail view has been opened once. Esc and choosing `deny` SHALL need only the arming delay.

#### Scenario: Deny without inspection
- **WHEN** a `bash` prompt's command does not fit, the user has not opened the detail view, and presses Esc 400 ms after the prompt was drawn
- **THEN** `answer` `deny` is sent

### Requirement: Grant program shown
A `bash` prompt offering `allow-session` SHALL show the canonical program path and the working directory from its `grant` item as part of its target, both subject to the target-visibility rule and shown in the detail view.

#### Scenario: Two installations of one program
- **WHEN** the engine offers a session grant for `dart test a.dart` with program `/opt/sdk-b/bin/dart` while `/opt/sdk-a/bin/dart` also exists
- **THEN** the prompt shows `program /opt/sdk-b/bin/dart` and `in <directory>` before the choices

### Requirement: Prompt detail and free-text answers
A prompt's target SHALL never be cut silently: what does not fit shows `target continues (Ctrl+O)`. With a prompt open, Ctrl+O SHALL open a prompt detail overlay showing the whole target, input and preview, scrollable, and closing it returns to the prompt unanswered.

#### Scenario: Long input
- **WHEN** a `write` prompt has a 300-line preview in a 30-row terminal and the user presses Ctrl+O
- **THEN** the detail overlay shows the whole preview, scrollable, and Esc returns to the prompt with nothing answered

### Requirement: Typed answers
A question with `allow_text: true` SHALL offer `type an answer` as its last row. Choosing it sets the current draft aside, and the composer edits the answer; Enter sends it. After the answer is sent, refused, withdrawn or left with Esc, the set-aside draft SHALL come back unchanged. An answer whose encoded line would exceed 1 MiB SHALL NOT be sent: the dock shows `answer too large to send (limit 1 MiB)` and the answer stays in the composer.

#### Scenario: Free-text question over a draft
- **WHEN** the draft holds `fix the parser`, a question with no choices opens, and the user types `use main` and presses Enter after the arming delay
- **THEN** `answer` with text `use main` is sent, and the draft holds `fix the parser` again

#### Scenario: Choices and free text
- **WHEN** a question with choices `main` and `dev` and `allow_text: true` is open
- **THEN** the prompt lists `main`, `dev` and `type an answer`

#### Scenario: Question withdrawn while typing
- **WHEN** the user is typing an answer and the engine withdraws the question
- **THEN** the answer editor closes and the set-aside draft comes back

#### Scenario: Oversized answer
- **WHEN** the typed answer would make an `answer` line over 1 MiB
- **THEN** nothing is sent, the dock shows `answer too large to send (limit 1 MiB)`, and the answer stays in the composer

### Requirement: Answer buffer
The answer editor SHALL edit a buffer separate from the set-aside draft, and both SHALL count against the 4 MiB editing budget. Text returned while the answer editor is open SHALL go to the front of the set-aside draft, never into the answer.

#### Scenario: Near-full draft set aside
- **WHEN** the draft holds 3.9 MiB, the user chooses `type an answer` and pastes 300 KiB
- **THEN** the paste is refused with a notice, and the draft is unchanged when the editor closes

#### Scenario: Steer returned while answering
- **WHEN** the user is typing the answer `main` and a steer `use the fake clock` is refused
- **THEN** the answer is still `main`, and after the editor closes the draft starts with `use the fake clock`

### Requirement: Queued input and steering
While a turn runs, Enter SHALL add the draft to a visible queue above the composer instead of submitting it. When the client learns that the watched exchange's request completed with state `done`, from an update or from a snapshot, it SHALL submit the whole queue as one prompt, joined by blank lines. When the exchange ends otherwise, the queue SHALL move back to the front of the draft and nothing is sent. Each exchange end SHALL be handled once, however the client learns of it.

#### Scenario: Queue sent after the turn
- **WHEN** the user queues `also run analyze` during a turn that ends `done`
- **THEN** one `submit` with text `also run analyze` is sent after the update completing the exchange's request

#### Scenario: End found in a snapshot
- **WHEN** the update completing the exchange's request is dropped, and the snapshot after the resync shows it completed `done`
- **THEN** the queue is submitted once

#### Scenario: End seen twice
- **WHEN** the client receives the completing update and then a snapshot that also shows the exchange ended
- **THEN** only one `submit` is sent

#### Scenario: Queue after an interrupt
- **WHEN** the user interrupts a turn while the queue holds two messages
- **THEN** nothing is submitted, and the draft holds both messages joined by a blank line

### Requirement: Sends checked against the line limit
Before submitting the queue at a `done` end, and before Alt+M, the client SHALL encode the command and check the 1 MiB line limit, escaping included. A queue that does not fit SHALL move to the front of the draft with the notice `too large to send in one message (limit 1 MiB)`; an Alt+M that does not fit SHALL send nothing and move nothing.

#### Scenario: Queue too large to send
- **WHEN** the queue holds three messages of 400 KiB each and the exchange ends `done`
- **THEN** no `submit` is sent, the three messages move to the front of the draft joined by blank lines, and the dock shows `too large to send in one message (limit 1 MiB)`

#### Scenario: Escaping makes the queue too large
- **WHEN** the queue holds 600 KiB of text made of control characters, under 1 MiB raw but over it once JSON-escaped, and the exchange ends `done`
- **THEN** no `submit` is sent, the queue moves to the draft, and the dock shows the size notice

#### Scenario: Alt+M too large
- **WHEN** the queue and draft together encode over 1 MiB and the user presses Alt+M
- **THEN** nothing is sent, the queue and draft stay as they were, and the dock shows the size notice

### Requirement: Steering from the composer
Alt+M SHALL move the whole queue and the draft, joined by blank lines, into one pending send in one step, leaving both empty, and send it as one `steer` to the running exchange, or as one `submit` when idle. A refused or dropped payload SHALL return whole. Text queued with Enter after Alt+M is a new queue. The client SHALL keep each sent text by request id until its outcome is known, and SHALL never resend a text by itself.

#### Scenario: Steer now
- **WHEN** a turn runs, the queue holds `use the fake clock` and the user presses Alt+M
- **THEN** one `steer` with that text and the running exchange's key is sent, and the queue row shows `steering` until a step lists it

#### Scenario: Steer refused
- **WHEN** a `steer` is refused with `idle: no exchange is running` after the user typed `more` into the draft
- **THEN** the steer text is put back at the front of the draft, followed by `more`

#### Scenario: Two dropped steers
- **WHEN** steers `first` then `second` were admitted and the exchange is interrupted, and the drop for `second` arrives first
- **THEN** the draft starts with `first`, then `second`

#### Scenario: Steer dropped
- **WHEN** a steer is recorded as dropped because the exchange was interrupted
- **THEN** its text is put back into the draft, the dock shows `steer not delivered: <reason>`, and no `dismiss` is sent yet

### Requirement: Returned text goes to the draft
Only text the user queued with Enter SHALL be sent without a key press. A refused `submit` or `steer`, a dropped steer, and a queue whose exchange ended other than `done` SHALL go to the front of the draft, never to the queue, ahead of anything typed since, and the draft SHALL never be sent by itself. Several returned texts keep their send order, oldest first, whatever order their outcomes arrive in.

#### Scenario: Steer refused just before a done end
- **WHEN** the queue holds `a` and the draft `b`, the user presses Alt+M, then queues `c` with Enter, the steer is refused `idle`, and then the update completing the exchange `done` arrives
- **THEN** one `submit` with `c` is sent, and the draft holds `a`, a blank line and `b`, which are not sent

#### Scenario: Done end before the steer's refusal
- **WHEN** the queue holds `a` and the draft `b`, the user presses Alt+M, then queues `c`, the exchange ends `done`, and then the steer's refusal `idle` arrives
- **THEN** one `submit` with `c` is sent at the end, and after the refusal the draft holds `a`, a blank line and `b`

#### Scenario: Refusal and end found in a snapshot
- **WHEN** after Alt+M on queue `a` and draft `b` and then queuing `c`, the steer's refusal arrives and the exchange's `done` end is learned only from a snapshot after a resync
- **THEN** one `submit` with `c` is sent, and the draft holds `a`, a blank line and `b`

#### Scenario: Refusal after the end
- **WHEN** the update completing the exchange `done` arrives, the queue is submitted, and then a steer's refusal `idle` arrives
- **THEN** the steer's text goes to the draft, and no second `submit` is sent

#### Scenario: Drop found in a snapshot
- **WHEN** a steer's drop update is lost and the snapshot after the resync shows it `failed` with `dropped: cancelled`
- **THEN** its text goes to the front of the draft once, and the queue is unchanged

#### Scenario: Steer refused because the queue is full
- **WHEN** a steer is refused with `too many queued steers` and the exchange later ends `done`
- **THEN** the steer's text stays in the draft, and only the queue is submitted

### Requirement: Undelivered steers from earlier runs
At start and after every resync, the client SHALL list the snapshot's dropped steers that are not dismissed and not its own pending sends, and show `N undelivered steers (Alt+U)` in the status line while there are any. Nothing SHALL be sent as input by itself.

#### Scenario: Steer dropped by a restart
- **WHEN** the client starts on a session whose snapshot holds steer `s5`, `failed` with `dropped: interrupted` and not dismissed
- **THEN** the status line shows `1 undelivered steers (Alt+U)`, the draft is empty, and nothing is sent

### Requirement: Dismissal follows user action
The client SHALL send `dismiss` for an in-run dropped steer only when a `submit` or `steer` whose payload contains its text is admitted, or the user clears the draft holding it with Ctrl+C.

#### Scenario: Client dies before the user acts
- **WHEN** a steer is dropped and returned to the draft, and the client dies before the user sends or clears it
- **THEN** no `dismiss` was sent, and the next start lists it under `1 undelivered steers (Alt+U)`

#### Scenario: Restored text sent
- **WHEN** the returned text is part of a `submit` that is admitted
- **THEN** the client sends `dismiss` for the dropped steer

### Requirement: Restoring an undelivered steer
Alt+U SHALL open an overlay listing the undelivered steers, oldest first. Enter SHALL move a steer's text to the front of the draft and send `dismiss`, `d` SHALL send `dismiss` alone, and `y` SHALL copy the text. A text that would take the draft past 4 MiB SHALL NOT be moved, and the overlay shows `draft full: copy it with y`.

#### Scenario: Restore a steer
- **WHEN** the user opens the list with Alt+U and presses Enter on `s5`
- **THEN** `s5`'s text is at the front of the draft, `dismiss` is sent for `s5`, and the status segment is gone

#### Scenario: Recovered text larger than the draft budget
- **WHEN** the session holds eight undelivered steers of 750 KiB each from another client
- **THEN** the client starts with an empty draft and lists all eight; restoring them one by one moves the first five, and the sixth shows `draft full: copy it with y`

### Requirement: Pending text budget
The draft, the queue and all pending or undelivered text sent in this client run, with their separators, SHALL fit in 4 MiB together, and input that would exceed it is refused with a notice. At most 16 steers and one `submit` SHALL be pending at once.

#### Scenario: Draft full with a steer pending
- **WHEN** a 900 KiB steer is pending and the draft and queue hold 3,180 KiB
- **THEN** a further 100 KiB paste is refused with a notice, so the steer's text can return without passing 4 MiB

### Requirement: Pending sends
Only the command's reply settles whether it was admitted; a pending send absent from a snapshot SHALL stay pending.

#### Scenario: Snapshot before the reply
- **WHEN** a `steer` is sent, a snapshot that does not list it arrives, and then the reply `admitted`
- **THEN** the steer stays pending through the snapshot, its text is not returned to the draft, and it is delivered once

#### Scenario: Snapshot after admission
- **WHEN** the snapshot already shows the steer admitted and its reply arrives after it
- **THEN** the steer is tracked once as admitted

### Requirement: Slash commands
Typing `/` at the start of an empty draft SHALL open a completion popup listing the client's commands (`/sense`, `/context`, `/model`, `/effort`, `/help`, `/quit`). Any other `/name` is sent to the engine as typed, which expands or refuses it. A client command SHALL run in the client and never be sent as a prompt. `//` at the start sends the rest with one slash, as the engine defines.

#### Scenario: Complete a command
- **WHEN** the user types `/se` and presses Tab
- **THEN** the draft becomes `/sense` and Enter opens the `/sense` overlay without sending `submit`

#### Scenario: Unknown client command
- **WHEN** the user submits `/sens`
- **THEN** it is sent as `submit`, and the engine's refusal shows in the dock

### Requirement: Sense view
`/sense` SHALL show the sensorium block admitted for the latest step that has one: its exact text, its token count against the cap recorded with that block, its folds, and the label `admitted for step <n>`. A block recorded without a cap shows its token count alone, and when the current cap from `hello` differs from the recorded one, the view adds `current cap <n>`. Sections fold like tool cards, and Ctrl+O unfolds them. It SHALL never call the block current or say that the model received it.

#### Scenario: Latest admitted block
- **WHEN** step 7 admitted a block of 812 tokens with a cap of 2,000
- **THEN** `/sense` shows `admitted for step 7`, `812 / 2000 tokens` and the block's text

#### Scenario: Cap changed before a resume
- **WHEN** step 7 admitted 1,800 tokens under a cap of 2,000, the cap is then set to 1,000, and the session is resumed
- **THEN** `/sense` shows `1800 / 2000 tokens` and `current cap 1000`

#### Scenario: Block from before the cap was recorded
- **WHEN** the latest block's step has no recorded cap
- **THEN** `/sense` shows `812 tokens` with no cap

#### Scenario: No block yet
- **WHEN** the session has no step with a sensorium block
- **THEN** `/sense` shows `no sensorium block admitted yet`

### Requirement: Model and effort switching
`/model` and `/effort` SHALL open a picker of the models and efforts listed in `hello` and send `select` for the choice. The status line SHALL show the selection in force for the next exchange, and mark it `(next turn)` while a running exchange still uses the old one. A `submit` refused because the history no longer fits the model SHALL return its text to the draft and show the refusal.

#### Scenario: Switch during a turn
- **WHEN** the user picks effort `high` while an exchange admitted with `medium` runs
- **THEN** `select` is sent, the status line shows `high (next turn)` until that exchange ends, and then `high`

### Requirement: Model picker during a turn
While a turn runs, `/model` SHALL say `model can change after this turn` and send nothing; `/effort` SHALL work at any time.

#### Scenario: Model picker during a turn
- **WHEN** the user runs `/model` while a turn runs
- **THEN** no picker opens, nothing is sent, and the dock shows `model can change after this turn`

#### Scenario: Refused model
- **WHEN** the engine refuses a `select` for a model
- **THEN** the status line keeps the old model and the dock shows the refusal

### Requirement: Selection counter in the client
The client SHALL keep the `(selection, offset)` pair of the last status it applied, from a `compaction_status`, a snapshot or a `select` reply, and drop a `compaction_status` whose pair is lower, compared selection first.

#### Scenario: Old status after a switch
- **WHEN** the client applied `selection` 4 and then receives a `compaction_status` for `selection` 3
- **THEN** that status is dropped and the context segment is unchanged

#### Scenario: Select reply before an old status
- **WHEN** the client applied status `(3, 9000)`, then the `select` reply carrying status `(4, 9400)`, then receives a `compaction_status` `(3, 9400)`
- **THEN** that status is dropped, and the status line shows the model and capacity from the reply

#### Scenario: Older status of the same selection
- **WHEN** the client applied a status for selection 4 at offset 9,400 and then receives one for selection 4 at offset 9,000
- **THEN** that status is dropped

### Requirement: Status line
The status line SHALL show the model and effort, the context in use with its route-qualified capacity (marked `estimated` when it is estimated, and showing `unknown` for whichever of usage or capacity is unknown), the workspace path, the running job count and the session id. When it does not fit, segments SHALL drop in a fixed order: session id, then jobs, then the path shortened and then dropped, keeping model and context to last.

#### Scenario: Unknown capacity
- **WHEN** the compaction status reports the capacity as unknown
- **THEN** the context segment reads `<used> / unknown`, never a number for the capacity

#### Scenario: Usage unknown after compaction
- **WHEN** the capacity is known as 400,000 and usage is unknown after a native compaction boundary
- **THEN** the context segment reads `usage unknown / 400000`, never an invented number

#### Scenario: Estimated usage
- **WHEN** the compaction status reports an estimated usage of 12,000
- **THEN** the context segment reads `12000 estimated / <capacity>`, spelled out, not abbreviated

#### Scenario: Narrow terminal
- **WHEN** the terminal is 40 columns wide
- **THEN** the session id and job count are dropped first and the model and context segments remain

### Requirement: Context view
`/context` SHALL open an overlay of the current compaction status in full: provider, route, policy and its source, capability state and reason, the selected boundary, budget quality and calibration state. Unknown usage SHALL read `unknown`, distinct from `estimated`. When the policy is stopped or unsupported, the status line SHALL show `compaction: stopped (/context)`.

#### Scenario: Unsupported policy
- **WHEN** the compaction status reports the policy stopped with reason `capability missing`
- **THEN** the status line shows `compaction: stopped (/context)`, and `/context` shows the policy, its source and the reason

### Requirement: Usage footer
Each settled assistant answer SHALL end with a footer giving its input, cached and output token totals from the steps' recorded usage, and the exchange's elapsed time only when this client saw it start and end. Cost SHALL NOT be shown.

#### Scenario: Footer from usage
- **WHEN** an exchange of two steps recorded usage of 1,000 and 500 input tokens
- **THEN** its footer shows 1,500 input tokens and no cost

#### Scenario: Usage missing
- **WHEN** a step has no recorded usage
- **THEN** the footer shows `usage unknown` for that exchange rather than a partial total

### Requirement: Exit restores the terminal
On `/quit`, Ctrl+D on an empty draft, engine exit, a client error, `SIGTERM` or `SIGHUP` on Linux, or a console close, logoff or shutdown event on Windows, the client SHALL shut down in this order: stop reading input, stop drawing frames, leave the alternate screen and restore the keyboard, mouse and paste modes it changed (once, by one owner, on every path), close the engine as the line client does, then print the transcript.

#### Scenario: Exit with a prompt open
- **WHEN** the user runs `/quit` while a permission prompt is open and a child job runs
- **THEN** the modes are restored before the engine is closed, the engine closes within the line client's shutdown limit, and the transcript is printed after it

#### Scenario: Terminated
- **WHEN** the client receives `SIGTERM` while the alternate screen is active
- **THEN** the same shutdown runs and the terminal modes are restored

#### Scenario: Crash in the client
- **WHEN** an uncaught error is thrown in the client while the alternate screen is active
- **THEN** the terminal modes are restored, the error is printed to standard error, and the exit code is 1

### Requirement: Shutdown steps and errors
Each shutdown step SHALL run even if an earlier one failed. The errors SHALL be printed after the terminal is restored, and the exit code is then 1.

#### Scenario: Engine close fails
- **WHEN** closing the engine throws during shutdown
- **THEN** the transcript is still printed, the error follows the restored terminal on standard error, and the exit code is 1

#### Scenario: Restore fails partway
- **WHEN** the backend's write that leaves the alternate screen throws during the restore
- **THEN** the later restore steps still run (mouse, paste and keyboard modes off, console or termios modes restored), the engine is closed, the error is printed on standard error, and the exit code is 1

### Requirement: Engine diagnostics in the fullscreen client
The fullscreen client SHALL NOT write the engine's standard error to the terminal while the screen is active. It SHALL keep the last 64 KiB in a ring, show `engine wrote diagnostics (shown after exit)` once, and after the terminal is restored write the ring to standard error through the plain safe text form, preceded by `<n> earlier bytes omitted` when it overflowed.

#### Scenario: Engine writes control sequences to stderr
- **WHEN** the engine writes `ESC[2J` and a warning line to its standard error during a turn
- **THEN** no byte of it reaches the terminal while the screen is active, and after exit standard error holds `\u{001B}[2J` and the warning line

### Requirement: Input reader stops first
Shutdown SHALL wait for the input reader to report that it stopped before restoring the terminal, with a 1 s hang guard; when the guard fires it notes `input reader did not stop` and goes on. The reader SHALL leave both of its waits, for input and for handoff credit, when told to stop.

#### Scenario: Reader blocked on handoff
- **WHEN** shutdown starts while the input reader waits for handoff credit with 4 batches unacknowledged
- **THEN** the reader leaves that wait, reports that it stopped, and the terminal is restored after that report

### Requirement: Exit printout
After the terminal is restored, the client SHALL print the transcript to the normal screen in folded form, followed by the command that resumes the session. At most the last 20,000 lines are printed, preceded by `<n> earlier lines omitted` when cut.

#### Scenario: Normal exit
- **WHEN** the user runs `/quit` after two exchanges
- **THEN** the terminal is back on the normal screen with its modes restored, followed by the two exchanges' transcript and `kehai --session <id>`

#### Scenario: Long transcript
- **WHEN** the transcript is 25,000 lines in folded form at exit
- **THEN** the printout starts with `5000 earlier lines omitted` followed by the last 20,000 lines

### Requirement: Text not delivered at exit
After the transcript and the resume command, the exit printout SHALL list, each under its own heading and only when non-empty, every pending send with no reply (`sent, delivery unknown (request <id>)`), the queue (`queued, not sent`) and the draft (`draft, not sent`), through the plain safe text form. The client SHALL NOT resend any of it.

#### Scenario: Engine dies with text not delivered
- **WHEN** the engine dies while steer `s9` with text `use the fake clock` has no reply, the queue holds `also lint` and the draft holds `half`
- **THEN** after the transcript and the resume command, standard output holds `sent, delivery unknown (request s9)` with that text, `queued, not sent` with `also lint`, and `draft, not sent` with `half`, and nothing is resent
