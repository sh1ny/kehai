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
- **WHEN** the safe-text renderer receives a Dart string containing an unpaired high surrogate U+D800 followed by a literal U+FFFD
- **THEN** the emitted frame draws the first character as U+FFFD in reverse video and the second as U+FFFD in normal style, and the frame is written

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
- **THEN** the prompt shows the target's first rows and `target continues (Ctrl+O)`, its choices stay visible, choosing an allow choice does nothing until a frame showing the detail view has been written, and Esc denies after the arming delay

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

### Requirement: Folded tail across replies
A folded card SHALL read its tail with `from: -4, lines: 4` and, while a reply stops below `total`, from `last + 1`, one forward read at a time per unit, until it holds the last four lines or the result ends. When a read of the same result in flight, or a range under busy backoff, overlaps the tail, the card SHALL instead read from its first missing tail line with a positive `from` and a `lines` count ending before that read. The hint SHALL count the lines before the first shown.

#### Scenario: Four large lines
- **WHEN** at width 100 a folded card's 120-line result ends in four lines each holding 50 KiB of ASCII `a` characters, the cache has room for all four without trimming, and every read succeeds
- **THEN** the client reads lines 117, 118, 119 and 120 in four replies, the card shows all four, and the hint says `+116 lines (Ctrl+O)`

#### Scenario: Oversized first tail line
- **WHEN** with an empty cache, a folded card's result has exactly 120 lines, line 117 contains 200 KiB of ASCII `a` characters, lines 118 to 120 each contain `done`, and every read succeeds
- **THEN** the first reply holds line 117 cut with `cut: true`, the second holds 118 to 120, the card shows all four with `line cut at 64 KiB` under the first, and the hint says `+116 lines (Ctrl+O)`

#### Scenario: Recovery after a partly committed tail
- **WHEN** a folded card's 120-line result has four tail lines each holding 50 KiB of ASCII `a` characters, line 117 is committed while the card is the head, a scroll puts another card above it, line 118 arrives and is staged, the continuation from line 119 is sent, and another scroll drops staged line 118 while line 117 stays committed; a read credit is free for recovery, every outstanding and subsequent read succeeds, and the final viewport leaves enough cache capacity for all four tail lines without trimming
- **THEN** the recovery read is `from: 118, lines: 1`, line 117 is not read again, no two outstanding reads overlap, every credit is released once, and lines 117 to 120 end up shown whole with no cut notice

### Requirement: Visible result pages pinned
For a given viewport, fold state and generation, the client SHALL commit visible output line by line in viewport order, whatever order replies arrive in, and SHALL NOT evict a visible unit for another, except in the busy-retry admission pass. When the next line does not fit the cache charge, the unit SHALL keep the lines before it and show `output not loaded; scroll or resize to load` for the rest. No range SHALL be read twice until one of those changes or a start move frees charge.

#### Scenario: Cache saturated by the viewport
- **WHEN** at width 100 an unfolded card's output is 80 lines of 60,000 ASCII `a` characters each (600 rows each, one line per reply), the viewport shows the end of line 40 and the start of line 41, and it stays still (page 1's fitting prefix reaches its visible line 40, so its admission start stays at line 1)
- **THEN** each line costs 69,664 (60,000 + 64 + 600 × 16) and each page 256 more: page 1 (lines 1 to 40) takes 2,786,816, leaving 1,407,488, so page 2 keeps lines 41 to 60 (1,393,536); lines 61 to 80 show `output not loaded; scroll or resize to load`, and no further `result` read is sent while nothing changes

#### Scenario: Replies out of order before a frame
- **WHEN** 8 folded cards with distinct output (8 different handles) are visible, each tail one reply of 4 lines of 1 KiB, the next frame is held, and each group of four reads completes in reverse order of request
- **THEN** cards 1 to 4 are read first, cards 2 to 4 wait in staging until card 1 is committed, cards 5 to 8 are read only as credits return, reads in flight and staged replies never exceed 4 together, all 8 tails are committed in viewport order, no range is read twice, and the frame that follows draws them

#### Scenario: Slow head unit
- **WHEN** with the same 8 cards the read for card 1 is held while cards 2 to 4 reply at once
- **THEN** cards 2 to 4 are staged, the read for card 5 is not sent while card 1 is held, and when card 1 arrives cards 1 to 4 are committed in order and cards 5 to 8 are read

#### Scenario: Credits held when a new card scrolls in
- **WHEN** reads for visible cards A to D hold all 4 credits, the user scrolls up so card X above A, with a handle none of them shares, becomes visible with A to D, and the replies for A, B, C and D arrive in that order, all before X's reply
- **THEN** A's reply is processed while X holds no credit and is dropped; its credit goes to X's read before B's reply is processed; B to D are then staged; reads in flight and staged replies never exceed 4; once X is committed A is read again, and the lines held match a cold cache at that view

#### Scenario: Continuation orphaned by a view change
- **WHEN** card B's tail needs two replies, its first is staged and its continuation is in flight, the user scrolls so card X becomes visible above B, and B's continuation arrives after X's read has taken a credit and before B is read again
- **THEN** the staged first reply was dropped at the view change, the continuation is dropped on arrival because it does not follow a committed or staged line, B is read again from its first tail line, and its lines end up contiguous and the same as for a cold cache

#### Scenario: More than 64 units fit
- **WHEN** the scheduler is given 70 visible units with 70 distinct result handles in viewport order at width 100 (a test of the loader, not of the drawn screen), each a folded tail of 4 printable ASCII lines of 100 bytes, one row each
- **THEN** all 70 tails are read and committed, the charge is exactly 68,320 (70 × (256 + 4 × (100 + 64 + 16))), and none shows `output not loaded`

#### Scenario: Warm cache after scrolling up
- **WHEN** the cache holds the visible lines of page 2 of that card in full after the user looked only at page 2, and the user scrolls up to the view of the first scenario
- **THEN** lines of page 2 are trimmed from the end to make room, and the lines held are exactly lines 1 to 60, as for a cold cache at that view

#### Scenario: Identical output scrolled in
- **WHEN** reads for visible cards A to D hold all 4 credits, card X scrolls into view above A, and X's output is identical to A's, so both show the same handle and folded-tail range
- **THEN** X and A share one unit placed at X, A's read in flight now serves it with its credit, no second read is sent, the reply is committed once and charged once, and both cards draw it

#### Scenario: Shared unit with a staged reply scrolled to the head
- **WHEN** A is the head and in flight, card B's two-reply tail has its first reply staged and its continuation in flight, and the user scrolls so card X, with B's handle and range, appears above A, and the fixture releases the old continuation before the replacement first reply
- **THEN** the unit moves to X and becomes the head; the view change drops the staged first reply and returns its credit, which goes to the unit's read from its first tail line, sent with a positive `from` and a `lines` count ending just before the old continuation's first line (for a 120-line result whose first reply held line 117, `from: 117, lines: 1`), so no two outstanding reads overlap; the old continuation follows no held line and is dropped, and the continuation is then read again; every credit, the discarded continuation's included, is released once, reads in flight and staged replies never exceed 4, the unit is committed once, charged once, and both X and B show the whole tail

#### Scenario: Old continuation arriving after the replacement first reply
- **WHEN** as above, but the replacement first reply is committed before the old continuation arrives (the fixture releases them in that order)
- **THEN** the replacement first read was `from: 117, lines: 1` in the 120-line case, the old continuation follows a committed line and is kept, no second continuation read was sent while it was in flight, every credit is released once, the whole tail is shown, reads in flight and staged replies never exceed 4, and the unit is committed and charged once and drawn identically in X and B

#### Scenario: Later reply first
- **WHEN** 100 KiB of charge remains, unit A will be charged 60 KiB in one reply, unit B below it has two replies of one line each charged 35 KiB (B's unit charge counted in its first line), and both of B's replies arrive before A's
- **THEN** B's replies wait in staging, A is committed, then B's first reply, and B's second reply does not fit and is dropped; the same lines are held as when A arrives first

#### Scenario: Blank lines scrolled
- **WHEN** the user scrolls through 2,000 pages of a result made of empty lines and back to the first
- **THEN** the cache never holds more than 4 MiB of charge, early pages are evicted, and the first page is read again through `result`

### Requirement: Pages larger than the cache
When the lines admitted for a unit omit its first visible line because a line at or before it does not fit, its start SHALL move to that line, releasing earlier lines, keeping received lines from it and reading only missing ones, with `earlier lines not loaded; scroll up to load` above. Replies SHALL be kept only from the start or after a held line; one in flight across a moved or reset start is dropped and no read overlaps it. A view change SHALL reset the start.

#### Scenario: Page of DEL lines with a cold cache
- **WHEN** with an empty cache an unfolded card at width 100 shows a 40-line page whose lines each hold 60,000 DEL characters (136,864 bytes charged a line, one line per reply), line 35 is the top row, and the view stays still
- **THEN** lines 1 to 30 are admitted, line 31 does not fit, the start moves to line 35, lines 1 to 30 are released, lines 35 to 40 are read once each and shown, the lines above show `earlier lines not loaded; scroll up to load`, reads in flight and staged replies never exceed 4, no range is read twice, and the charge never exceeds 4 MiB

#### Scenario: Scrolling inside the large page
- **WHEN** after that the user scrolls so line 40 is the top row, and later back so line 1 is the top row
- **THEN** at line 40 the start resets, moves to line 40 when the pass stops at line 31, and only line 40 is held; at line 1 lines 1 to 30 are admitted and lines 31 to 40 show `output not loaded; scroll or resize to load`

#### Scenario: Scroll while a read from the moved start is in flight
- **WHEN** the start has moved to line 35 and its read is in flight, and the user scrolls so line 1 is the top row before the reply arrives, with a read credit free for the replacement read
- **THEN** the start resets to line 1, the read from line 1 is sent at once while the read from line 35 is outstanding, asks for at most lines 1 to 34 and takes its own credit, the reply for line 35 follows no held line and is dropped on arrival with its credit returned, no second read from line 35 is sent, and lines 1 to 30 end up held as for a cold cache

#### Scenario: Large page shown by two cards
- **WHEN** the same result is shown by two cards and the earlier card has line 35 as its top row
- **THEN** one unit is charged once, its start moves to line 35 as above, and the later card shows the same held range

#### Scenario: Move inside the triggering reply
- **WHEN** with an empty cache an unfolded 40-line page at width 100 has lines 1 to 31 of 60,000 DEL characters each (136,864 bytes charged a line) and lines 32 to 40 of one ASCII character, line 35 is the top row, and the reply from line 31 holds lines 31 to 40
- **THEN** lines 1 to 30 are admitted, line 31 does not fit, the start moves to line 35, lines 1 to 30 are released, lines 35 to 40 are taken from that reply and shown, lines 31 to 34 are dropped, no read of lines 35 to 40 is sent, the reply's credit is released once, reads in flight and staged replies never exceed 4, and the charge never exceeds 4 MiB

#### Scenario: First visible line does not fit
- **WHEN** with an empty cache the DEL page of 40 lines (136,864 bytes charged a line, one line per reply) has line 31 as its top row and the view stays still
- **THEN** lines 1 to 30 are admitted, line 31 does not fit, the start moves to line 31, lines 1 to 30 are released, line 31 is admitted from the reply that triggered the move without a second read, lines 32 to 40 are read and admitted, reads in flight and staged replies never exceed 4, and the charge never exceeds 4 MiB

#### Scenario: Start moves inside an obsolete read
- **WHEN** the DEL page's start has moved to line 35 and the read for lines 35 to 40 is held, the user scrolls so line 40 is the top row, the reset admission reads lines 1 to 30 one line per reply (stopping before line 35) and line 31 does not fit, so the start moves to line 40, and then the held read is released
- **THEN** no read of line 40 is sent while the held read is in flight, the held reply is discarded on arrival with its credit released once, line 40 is then read and shown, no two outstanding reads overlap, reads in flight and staged replies never exceed 4, and the charge never exceeds 4 MiB

#### Scenario: Start moves past an obsolete read
- **WHEN** with the DEL page the read for lines 35 to 40 is held, the user scrolls so line 32 is the top row, line 31 does not fit, the start moves to 32 and the read for lines 32 to 34 is sent and held, the read for 35 to 40 is then released, and the user scrolls so line 40 is the top row and line 31 again does not fit; a read credit is free for each replacement read
- **THEN** the reply for 35 to 40 is discarded with its credit released once; after the last scroll the read of line 40 is sent at once while the read for 32 to 34 is still in flight, that reply is discarded on arrival with its credit released once, line 40 is shown, no two outstanding reads overlap, reads in flight and staged replies never exceed 4, and the charge never exceeds 4 MiB

### Requirement: Reads never overlap across units
Outstanding `result` ranges for one generation and handle SHALL never overlap, across units as well as within one. After a fold change, a read in flight for the old unit SHALL be dropped on arrival with its credit released once; the new unit SHALL read only from its first missing line, worked out when a credit frees: then when that line lies before the old range (stopping before it) or after it, and after the old read settles when it lies inside.

#### Scenario: Unfold while the tail read is held
- **WHEN** a folded card's 120-line result contains one ASCII `a` character per line, its tail read for lines 117 to 120 is held, and Ctrl+O unfolds the card with its last page, lines 81 to 120, visible in an otherwise empty cache with a free read credit
- **THEN** a read `from: 81, lines: 36` is sent at once, no read of lines 117 to 120 is sent while the held read is in flight, the held reply is dropped on arrival with its credit released once, lines 117 to 120 are then read, lines 81 to 120 end up shown, reads in flight and staged replies never exceed 4, and no two outstanding reads overlap

#### Scenario: Fold while the page read is held
- **WHEN** an unfolded card's read for lines 81 to 120 of a 120-line result containing one ASCII `a` character per line is held, and Ctrl+O folds the card with its tail visible in an otherwise empty cache
- **THEN** no tail read is sent while the page read is in flight, the page reply is dropped on arrival with its credit released once, the tail is then read and lines 117 to 120 are shown, reads in flight and staged replies never exceed 4, and no two outstanding reads overlap

#### Scenario: Fold to a tail that straddles a held page read
- **WHEN** an unfolded card's read for lines 81 to 120 of a 122-line result, every line one ASCII character, is held, and Ctrl+O folds the card, whose tail is lines 119 to 122
- **THEN** no read is sent while the page read is in flight, lines 121 and 122 are not read ahead of line 119, the successful page reply is dropped on arrival with its credit released once, the tail is then read from line 119, lines 119 to 122 are shown, no two outstanding reads overlap, no line is committed twice in the new view, reads in flight and staged replies never exceed 4, and the charge never exceeds 4 MiB

#### Scenario: Fold while a page read covers the tail's end
- **WHEN** an unfolded card's read for lines 121 and 122 of a 122-line result containing one ASCII `a` character per line is held, Ctrl+O folds the card with a free read credit and its tail, lines 119 to 122, visible in an otherwise empty cache, and in one run the page reply is released before the tail's first reply and in a second run after it
- **THEN** in both runs `from: 119, lines: 2` is sent at once and no overlapping request is sent, the page reply is dropped on arrival with its credit released once, lines 121 and 122 are read after it settles, all four tail lines are shown, and reads in flight and staged replies never exceed 4

#### Scenario: Fold while every credit is held
- **WHEN** four unfolded cards hold all 4 credits with reads in flight, one of them the read for lines 121 and 122 of a 122-line result, and Ctrl+O folds the cards so that result's tail, lines 119 to 122, belongs to the first visible card; in one run an unrelated read returns first, in a second run the 121-122 read returns first
- **THEN** no fifth read is sent; in the first run the freed credit goes to `from: 119, lines: 2` and lines 121 and 122 are read after the obsolete read settles; in the second run the obsolete reply is dropped with its credit released once and that credit goes to the ordinary first read `from: -4, lines: 4`, since nothing in flight overlaps the tail; obsolete replies release their credits once, no two outstanding reads overlap, and all four tail lines end up shown

### Requirement: Admission after a start move
After a unit's admission start moves, the client SHALL continue admission in viewport order over the later visible units from their first missing lines, as a cold cache would at that view with the moved start, and MAY read once more a range trimmed earlier in the view. A unit's start SHALL move at most once per view, and these reads SHALL share the four credits and the 4 MiB charge.

#### Scenario: Busy retry, trim, then a start move
- **WHEN** at width 100 unit A is an unfolded page whose lines 1 to 31 hold 60,000 DEL characters each (136,864 bytes charged a line) and lines 32 to 40 one ASCII character each, line 35 is A's top visible row, unit B below it holds one line of 60,000 DEL characters (137,120 bytes with its unit charge), A's first read is refused with `busy` while B is admitted, and A's retry returns lines 1 to 30 one line per reply, then lines 31 to 40 in one reply; every later read succeeds
- **THEN** after A's line 30 the pass trims B whole, line 31 does not fit, A's start moves to line 35, lines 1 to 30 are released, lines 35 to 40 are kept from that reply, B is read once more and shown, the lines held are A's 35 to 40 and all of B as on the path with no refusal, every credit is returned once, reads in flight and staged replies never exceed 4, and the charge never exceeds 4 MiB

#### Scenario: Orphan discarded before the start move
- **WHEN** in the busy-retry fixture B is instead an unfolded 40-line page of 6,000 DEL characters a line (13,744 bytes charged a line), B has committed lines 1 to 10 and its continuation from line 11 is held, A's retry commits its lines 1 to 30 and trims B to lines 1 to 6, B's continuation is released, and then A's reply with lines 31 to 40 is released; every later read succeeds
- **THEN** B's continuation is discarded with its credit released once and no read of B is sent before the move; after A's start moves to line 35, B is read from line 7 and all 40 of B's lines end up held, no two outstanding reads cover one range, reads in flight and staged replies never exceed 4, and the charge never exceeds 4 MiB

#### Scenario: Orphan still in flight across the start move
- **WHEN** as above, but A's reply with lines 31 to 40 is released while B's continuation from line 11 is still held, and that continuation is released afterwards; every later read succeeds
- **THEN** after the move B is read for lines 7 to 10 only, the continuation is discarded on arrival with its credit released once, B is then read from line 11, all 40 of B's lines end up held, no two outstanding reads cover one range, and both bounds hold

#### Scenario: Cancelled busy retry, then a start move
- **WHEN** in the orphan fixture B's continuation from line 11 is instead refused with `busy` at time 0 on the fake clock, A's retry then trims B to lines 1 to 6 and cancels B's retry, and A's reply with lines 31 to 40 moves A's start to line 35, once at 0.5 seconds and, in a second run, at 2 seconds; B's recovery replies arrive at once and a credit is free at each deadline; every later read succeeds
- **THEN** the cancelled timer never sends; in the first run B's read of lines 7 to 10 is sent at 0.5 seconds, stopping before line 11, its reply is kept before 1 second, and its read from line 11 is sent at 1 second; in the second run B's read from line 7 is sent at 2 seconds; all 40 of B's lines end up held, every credit is released once, no two outstanding reads cover one range, reads in flight and staged replies never exceed 4, and the charge never exceeds 4 MiB

#### Scenario: Recovery reply arrives after the busy deadline
- **WHEN** as in the first run above, but B's reply for lines 7 to 10 arrives at 1.5 seconds; every later read succeeds
- **THEN** no read from line 11 is sent before that reply is kept; the read from line 11 is sent when the reply is kept and a credit is free; all 40 of B's lines end up held, every credit is released once, reads in flight and staged replies never exceed 4, and the charge never exceeds 4 MiB

### Requirement: Busy retry admission
A `busy` refusal SHALL NOT count as a completed range read or stop the unit's retry. When the retry succeeds without a view change, the client SHALL run a new admission pass over the visible units in viewport order under the 4 MiB charge, trimming a later unit that no longer fits from its end, and SHALL run it again for each later reply of that unit until its range completes or a read of it fails; a trimmed range is read again only after a view change or a start move.

#### Scenario: Earlier unit retried after later units fill the cache
- **WHEN** with an unchanged viewport, visible unit A is refused with `busy`, later visible units fill the cache to exactly 30 KiB under 4 MiB, the last of them, Z, holds four lines charged 10, 10, 10 and 15 KiB, and A's retry after 1 second on the fake clock returns a reply charged 60 KiB
- **THEN** A is kept whole; Z keeps only its first line and shows `output not loaded; scroll or resize to load` after it; every other unit is unchanged; the total charge is at most 4 MiB; in-flight reads and staged replies together never exceed 4; and Z's trimmed lines are not read again

#### Scenario: Retry removes a whole later unit
- **WHEN** the same setup holds except that Z is one line charged 35 KiB
- **THEN** A is kept whole, Z holds no lines and shows `output not loaded; scroll or resize to load`, and Z is not read again until the view changes

#### Scenario: Retried tail split across four replies
- **WHEN** with an unchanged viewport, folded unit A (lines 117 to 120, each charged 10 KiB, A's unit charge counted within its first line) is refused with `busy`, later folded units leave 2 KiB free, the last of them, Z, is the tail of a 4-line result, its lines 1 to 4 charged 5, 5, 19 and 19 KiB respectively, and A's retry is answered in four one-line replies
- **THEN** A ends showing lines 117 to 120, Z keeps lines 1 and 2 with `output not loaded; scroll or resize to load` after them, the charge stays at most 4 MiB, and reads plus staged replies never exceed 4

#### Scenario: Same retried tail in one reply
- **WHEN** the same setup holds and A's retry is answered in one reply holding lines 117 to 120
- **THEN** A and Z end exactly as in the four-reply case

### Requirement: Busy continuation recovery
A `busy` continuation SHALL keep the unit's successful replies, committed or staged with their credits, release only the refused read's credit, stop holding back later units, and retry after 1 second from the line after the last success. A pass that trims the kept prefix before the retry SHALL cancel its timer; after a view change or start move, missing lines before the refused range are read at once, stopping before it, and that range not before its deadline.

#### Scenario: Busy continuation of an unfolded page
- **WHEN** at width 100, the page's lines 1 to 11 each contain 6,000 ASCII `a` characters and lines 12 to 40 each contain 1,000, so the first reply holds exactly lines 1 to 10 and the continuation from line 11 fits one reply, and the cache has room for every participating unit without trimming; an unfolded card's page covers lines 1 to 40, its first reply holds lines 1 to 10 and is committed, its continuation from line 11 is refused with `busy`, and the retry succeeds
- **THEN** lines 1 to 10 stay shown and charged, the card is not marked failed, the retry after 1 second on the fake clock asks for `from: 11, lines: 30`, and after it succeeds the card shows lines 1 to 40 with no range read twice

#### Scenario: Busy continuation of a folded tail
- **WHEN** at width 100, a folded card's tail covers lines 117 to 120 of a 120-line result, each tail line contains 40 KiB of ASCII `a` characters so each reply holds one line, the cache has room for all four lines without trimming, the reply for line 117 is committed, the continuation from line 118 is refused with `busy`, and the retry and subsequent continuations succeed
- **THEN** line 117 stays shown, the retry after 1 second on the fake clock asks for `from: 118, lines: 3`, and the tail ends showing lines 117 to 120

#### Scenario: Busy continuation behind an earlier unit
- **WHEN** at width 100, the page's lines 1 to 11 each contain 6,000 ASCII `a` characters and lines 12 to 40 each contain 1,000, so the first reply holds exactly lines 1 to 10 and the continuation from line 11 fits one reply, and the cache has room for every participating unit without trimming; earlier unit A has no reply yet, unit B covers lines 1 to 40 of such a page, B's first reply with lines 1 to 10 is staged, B's continuation from line 11 is refused with `busy`, and A is held past 1 second on the fake clock; B's retry succeeds with lines 11 to 40 while A is still held, and A's successful reply then arrives
- **THEN** B's staged reply keeps its credit, B's retry asks for `from: 11, lines: 30`, staged replies plus reads in flight never exceed 4, and when A's reply arrives A commits, then B's lines 1 to 40 commit in order with no range read twice

#### Scenario: Retry cancelled after its prefix is trimmed
- **WHEN** B has committed lines 1 to 10 and its retry from line 11 is pending, an earlier unit's successful busy retry trims B to lines 1 to 5, and B's timer then expires on the fake clock
- **THEN** no continuation or replacement read is sent for B while no view change or start move follows, lines 1 to 5 stay shown and charged, and the rest of B shows `output not loaded; scroll or resize to load`

#### Scenario: Busy continuation does not hold back later units
- **WHEN** at width 100, the page's lines 1 to 11 each contain 6,000 ASCII `a` characters and lines 12 to 40 each contain 1,000, so the first reply holds exactly lines 1 to 10 and the continuation from line 11 fits one reply, and the cache has room for every participating unit without trimming; unit A has committed lines 1 to 10 of such a 40-line page, units B and C have staged successful replies behind it, and A's continuation from line 11 and its retries at 1 and 2 seconds on the fake clock are refused with `busy`
- **THEN** after the first refusal A shows lines 1 to 10 then `output not loaded; scroll or resize to load`, B and C commit in the next frame, reads plus staged replies never exceed 4, and when A's retry at 3 seconds succeeds lines 11 to 40 are admitted by the busy-retry admission pass in viewport order

#### Scenario: Trimmed tail recovered before the busy deadline
- **WHEN** folded card B's 120-line result has four tail lines each holding 50 KiB of ASCII `a` characters, B has committed lines 117 and 118, its continuation from line 119 is refused with `busy` at time 0 on the fake clock, an earlier unit's successful retry trims B to line 117 and cancels B's retry, and at 0.5 seconds a scroll frees room while B stays visible; every later read succeeds, and after the scroll the cache has room for all four tail lines without trimming
- **THEN** the cancelled timer sends nothing, `from: 118, lines: 1` is sent at 0.5 seconds, line 117 is not read again, no request includes line 119 or 120 before 1 second, all four lines end up shown, and reads in flight and staged replies never exceed 4

### Requirement: Busy recovery from the admission start
A missing range under busy backoff SHALL become eligible no earlier than its deadline. Its first missing line SHALL be the current admission start or follow a held line, and the read SHALL be sent when a credit is free under the viewport-order rule. Lines before the current admission start SHALL never be required for recovery.

#### Scenario: Admission start moves inside a refused continuation
- **WHEN** an unfolded 40-line page holds 60,000 DEL characters per line, lines 1 to 30 are committed at width 100, the continuation from line 31 is refused with `busy` at 0 ms, an earlier unit's successful retry trims the retained prefix, and a resize at 500 ms leaves line 35 first visible at width 60, so admission moves to line 35; recovery of the preceding lines finishes before 1,000 ms and a credit is free at the deadline; the recovery read succeeds, and the cache has room for lines 35 to 40 without trimming
- **THEN** no request includes lines 31 to 40 before 1,000 ms, the cancelled timer sends nothing, recovery requests `from: 35, lines: 6` at 1,000 ms without requiring line 30 or 34 to be held, lines 35 to 40 are shown, every credit is released once, and the cache and credit bounds hold

### Requirement: Retries end at a view change
A view change SHALL cancel every pending busy retry of the old view, so an expiring timer sends nothing. The new view's admission SHALL read each unit from its first missing range under that view, from the first line after any committed prefix it keeps when its staged predecessor was dropped (its first line only when nothing is kept); a refused range keeps its earliest retry time, across fold changes too (Refusal deadlines survive fold changes).

#### Scenario: Scroll drops a staged predecessor before the retry
- **WHEN** A is the head unit, B's lines 1 to 10 are staged behind it, B's continuation from line 11 is refused with `busy`, a scroll then brings in a new head X while B stays visible, and B's retry timer expires on the fake clock before B's replacement first reply arrives; every later read succeeds
- **THEN** the old timer sends no read, B is read again with a first read from line 1, no read from line 11 is sent before that first reply is kept, and reads plus staged replies never exceed 4

#### Scenario: Busy retry dropped after a partly committed tail
- **WHEN** a folded card's 120-line result has four tail lines each holding 50 KiB of ASCII `a` characters, line 117 is committed, a scroll puts another card above it, line 118 arrives and is staged, the continuation from line 119 is refused with `busy` at time 0 on the fake clock, and at 0.5 seconds another scroll drops staged line 118 while line 117 stays committed; every later read succeeds, and the cache has room for all four tail lines without trimming; a read credit is free at 0.5 seconds
- **THEN** the old retry timer sends nothing, the recovery read is `from: 118, lines: 1` and is sent at once, line 117 is not read again, the read from line 119 is sent no earlier than 1 second, every credit is released once, reads in flight and staged replies never exceed 4, and lines 117 to 120 end up shown

#### Scenario: Busy retry dropped with no prefix kept
- **WHEN** a folded card's 120-line result has four tail lines each holding 50 KiB of ASCII `a` characters, lines 117 and 118 arrive separately and are staged behind an earlier unit, the continuation from line 119 is refused with `busy` at time 0 on the fake clock, and at 0.5 seconds a scroll drops both staged replies while the card stays visible; every later read succeeds, and the cache has room for all four tail lines without trimming
- **THEN** the recovery read is `from: 117, lines: 2`, no request includes line 119 or 120 before 1 second, the read from line 119 is sent no earlier than 1 second, all four tail lines end up shown, and reads in flight and staged replies never exceed 4

### Requirement: Refusal deadlines survive fold changes
An unexpired busy deadline SHALL belong to the refused lines of a generation and handle, not to the unit. Across a fold change in either direction, while the result stays in the read window, the new unit SHALL read no refused line before that deadline. Old retry timers SHALL send nothing, the new unit's other lines SHALL be read as usual, and no line outside the new unit SHALL be required.

#### Scenario: Fold during page backoff
- **WHEN** an unfolded card's 120-line result contains one ASCII `a` character per line, its read for lines 81 to 120 is refused with `busy` at 0 ms, the card folds at 500 ms and stays visible in an otherwise empty cache, and a credit is free at 1,000 ms
- **THEN** no request includes lines 117 to 120 before 1,000 ms, the old timer sends nothing, exactly one tail read is sent at 1,000 ms, and its successful reply shows all four lines

#### Scenario: Unfold during tail backoff
- **WHEN** a folded card's 120-line result contains one ASCII `a` character per line, its tail read for lines 117 to 120 is refused with `busy` at 0 ms, the card unfolds at 500 ms with lines 81 to 120 needed in an otherwise empty cache, and credits are free
- **THEN** lines 81 to 116 are read at 500 ms, stopping before line 117; no request includes lines 117 to 120 before 1,000 ms or before lines 81 to 116 are held, whichever comes later; the old timer sends nothing, and all 40 lines end up shown

### Requirement: Late refusal of an obsolete read
A `busy` refusal of an obsolete read, whatever made it obsolete (a fold change, a trim, an admission-start move, or a view change that dropped its staged predecessor), SHALL set the deadline of its refused lines before the reply is dropped, while the same generation and handle stay in the read window. Its credit SHALL be released exactly once, and neither the obsolete unit nor its timer SHALL be revived.

#### Scenario: Page refusal arrives after folding
- **WHEN** an unfolded card requests lines 81 to 120 of a 120-line result containing one ASCII `a` character per line at 0 ms, folds at 100 ms, and the obsolete read receives `busy` at 200 ms while the result stays visible
- **THEN** the old credit is released once, no request includes lines 117 to 120 before 1,200 ms, and exactly one tail read is sent at 1,200 ms if a credit is free

#### Scenario: Tail refusal arrives after unfolding
- **WHEN** a folded card's 120-line result contains one ASCII `a` character per line, it requests its tail, lines 117 to 120, at 0 ms, unfolds at 100 ms with lines 81 to 120 needed in an otherwise empty cache, and the obsolete tail read receives `busy` at 200 ms while credits are free
- **THEN** the old credit is released once, lines 81 to 116 are read at once, stopping before line 117, no request includes lines 117 to 120 before 1,200 ms or before lines 81 to 116 are held, whichever comes later, and all 40 lines end up shown

#### Scenario: Orphan refusal arrives after the start move
- **WHEN** in the orphan fixture B's continuation from line 11 stays outstanding across the trim to lines 1 to 6 and A's admission-start move, B recovers lines 7 to 10, and the obsolete continuation receives `busy` at 200 ms while B stays visible and a credit is free
- **THEN** the obsolete credit is released exactly once, no request includes lines 11 to 40 before 1,200 ms, exactly one read from line 11 is sent at 1,200 ms, all 40 lines end up held, and the cache and credit bounds hold

#### Scenario: Late refusal after a staged predecessor is dropped by scrolling
- **WHEN** B's line 117 is staged, its continuation for lines 118 to 120 is outstanding, a scroll moves the shared unit to the head and drops the staged reply, the old continuation receives `busy` at 200 ms, and the replacement line 117 commits at 300 ms while the result stays visible
- **THEN** the obsolete credit is released exactly once, no request includes lines 118 to 120 before 1,200 ms, exactly one continuation becomes eligible at 1,200 ms and is sent under the viewport-order credit rule, all four tail lines end up shown, and the cache and credit bounds hold

### Requirement: Read orphaned by same-view trimming
When an admission pass removes the predecessor of a read already in flight, ordinary or a retry, its reply SHALL be discarded on arrival and its credit released once, with no orphan recovery, replacement read or retry until the view changes or a later admission-start move allows one. A read overlapping such a read still in flight SHALL wait until it is discarded.

#### Scenario: Retry in flight when its prefix is trimmed
- **WHEN** B has committed lines 1 to 10, its retry from line 11 has been sent, an earlier unit's successful busy retry then trims B to lines 1 to 5, and B's reply for lines 11 to 40 is released
- **THEN** the reply is discarded, B's credit is released once, no read from line 6 or any other line of B is sent while neither a view change nor an admission-start move follows, and B shows lines 1 to 5 then `output not loaded; scroll or resize to load`

#### Scenario: Ordinary continuation in flight when its prefix is trimmed
- **WHEN** B's first reply with lines 1 to 10 is committed, its ordinary continuation from line 11 is in flight, and an earlier unit's successful busy retry trims B to lines 1 to 5 before that reply arrives
- **THEN** the continuation's reply is discarded with its credit released once, and no further read of B is sent while neither a view change nor an admission-start move follows

### Requirement: Card output reads
Card output SHALL be read only through `result`: the folded tail and, for unfolded cards, pages of 40 lines on demand. The client SHALL keep at most 4 `result` reads in flight and at most 4 MiB of cache charge (line bytes plus 64, 16 per wrapped row, 256 per unit). Each read SHALL carry the mirror generation, which a resync raises, and a reply for an older generation SHALL be dropped. A line returned with `cut: true` SHALL show `line cut at 64 KiB` under it.

#### Scenario: Result read fails
- **WHEN** the first `result` read of a card's unit is answered with `error`, before any of its lines arrived
- **THEN** the card shows its head and foot and the line `output unavailable: <reason>`, the rest of the transcript is unaffected, and no retry is sent; a `busy` first read is retried as Failed read settlement says, and a refused or failed continuation keeps its lines as Busy continuation recovery and Failed continuation settlement say

#### Scenario: Result read completes after a resync
- **WHEN** a visible card starts a `result` read in generation 7, the engine holds that read, a resync and replacement snapshot establish generation 8 with the same card and handle still visible, and the engine then completes the generation-7 read
- **THEN** the client discards the generation-7 reply without populating the generation-8 cache, releases the old read's credit exactly once, and obtains the visible output through a generation-8 read

#### Scenario: Result read completes after a resync removed its card
- **WHEN** a visible card starts a `result` read in generation 7, the engine holds that read, a resync and replacement snapshot establish generation 8 without that card, and the engine then completes the generation-7 read
- **THEN** the client discards the reply and releases its credit exactly once, without recreating the card or sending another read for it

#### Scenario: Wrapped lines evicted with their page
- **WHEN** at width 100 the user scrolls through 100 pages of one card, each of 40 lines of 2,000 ASCII `a` characters (20 rows each, 95,616 per page, 9,561,600 in all), and back to the first
- **THEN** at most 4 MiB of charge is held at any time, the first page's wrapped rows and measured height were evicted, no measured height is kept for any evicted page, and the first page is read again through `result`

#### Scenario: Eviction above the view
- **WHEN** an unfolded card's first page, above the view, is evicted while the view shows its page 3
- **THEN** the page's wrapped rows and measured height are gone, only the card's line count remains for it, the scroll bar moves to the estimate, and no visible row moves

#### Scenario: Overlong line
- **WHEN** an unfolded card's page holds a line returned with `cut: true`
- **THEN** the card shows the start of the line and `line cut at 64 KiB` under it

#### Scenario: Call without a result
- **WHEN** a call settles `failed` with reason `storage: disk full` and no result reference
- **THEN** the card shows `failed` and the reason, and no `result` read is sent

#### Scenario: Failed head read releases staged replies
- **WHEN** four visible cards have reads outstanding, the replies for cards two to four are staged, and an error addressed to the first read arrives
- **THEN** the first card shows `output unavailable: <reason>`, its credit is released, cards two to four are committed in viewport order, and another visible card can be read without scrolling or retrying the failed card

### Requirement: Failed read settlement
An `error` reply to, or a `busy` refusal of, a unit's first read SHALL settle the unit as failed: the card shows `output unavailable: <reason>`, the unit stops holding back later units, which commit in viewport order, and its credit is released. A unit refused with `busy` SHALL be retried while in the read window, no sooner than 1 second later on the client's injected clock, view changes included.

#### Scenario: Stalled head read with three staged successes
- **WHEN** four visible units are read, the head read stalls in the engine, and the other three replies arrive and are staged
- **THEN** after 10 seconds on the engine's fake clock the head unit's reply is `error` `result read timed out`, its card shows `output unavailable: result read timed out`, and the three staged units are committed in the next frame

#### Scenario: Busy refusal while reads are stalled
- **WHEN** four reads have timed out but their stalled file calls have not returned, and the client reads a newly visible unit
- **THEN** the engine refuses it with `busy: too many result reads` without starting a fifth file read, the card shows `output unavailable: busy: too many result reads`, and the client retries it no sooner than 1 second later on its fake clock

#### Scenario: Repeated view changes before the backoff ends
- **WHEN** a visible unit's first read is refused with `busy` at 0 ms on the fake clock, and the viewport changes at 50, 300 and 700 ms with the unit still in the read window and the same range needed
- **THEN** no read of that range is sent before 1,000 ms; at 1,000 ms the retry becomes eligible, and exactly one read is sent when the unit next receives a credit under the viewport-order rule

#### Scenario: Busy deadline while all credits are held
- **WHEN** the earliest visible unit's first read is refused with `busy` at 0 ms, four other reads hold all credits at 1,000 ms, and one obsolete read returns at 1,200 ms while the unit remains first and its range is still needed
- **THEN** no fifth read is sent at 1,000 ms, the obsolete reply releases its credit once, exactly one retry is sent at 1,200 ms using that credit, and reads in flight plus staged replies never exceed 4

### Requirement: Failed continuation settlement
A continuation that fails with `error` SHALL keep the unit's successful replies: committed lines stay shown and charged, and staged replies keep their credits and commit in viewport order, each credit released once. The failed read's credit SHALL be released at once, the card SHALL show `output unavailable: <reason>` after the last successful line unless admission stops first, and the unit then stops holding back later units.

#### Scenario: Continuation fails behind an outstanding unit
- **WHEN** earlier unit A is outstanding, unit B's replies for lines 1 to 10 and 11 to 20 are staged, B's read from line 21 returns `result read timed out`, A then completes successfully in one reply, and the cache has room for A and all 20 successful lines of B without trimming
- **THEN** credits in use drop from 4 to 3 at once; when A's reply arrives A commits, then B's lines 1 to 20 commit and their two credits are released, and B shows `output unavailable: result read timed out` after line 20; later units then commit

#### Scenario: Same failure after the earlier unit committed
- **WHEN** the same units, successful replies and cache room hold, but A commits before B's read from line 21 fails, B's lines 1 to 20 having committed in turn
- **THEN** B ends with exactly the same lines and marker as in the previous scenario, and every credit is released exactly once

### Requirement: Staged replies of a failed unit admitted
The successful staged replies of a unit whose continuation failed SHALL pass ordinary cache admission. When a line does not fit, admission SHALL stop there: the rest of its staged replies are discarded, each credit released once, and the card shows `output not loaded; scroll or resize to load` at that point instead of the failure marker.

#### Scenario: Failed unit's staged lines exceed the cache
- **WHEN** 100 KiB of charge remains, outstanding unit A will be charged 60 KiB, unit B has two staged replies of one line each charged 35 KiB (B's unit charge counted in its first line), and B's third read fails with `result read timed out` before A's reply arrives
- **THEN** A commits, B's first line commits, B's second staged reply is discarded with its credit released once, B shows `output not loaded; scroll or resize to load` after its first line and no failure marker, 5 KiB of charge remains, and no credit is held for A or B

#### Scenario: Same overflow when the failure arrives after A
- **WHEN** the same setup holds but A commits before B's third read fails
- **THEN** B ends with the same retained line, marker, charge and credit count as in the previous scenario

### Requirement: Card reads around the view
The client SHALL send `result` reads only for cards in the visible window and one window above and below it, visible cards first. A read already queued or in flight for the same generation, handle and range SHALL NOT be sent again, and a queued read whose card has left that range SHALL be dropped before it is sent.

#### Scenario: Large resumed session
- **WHEN** the client starts on a session with 2,000 settled folded cards, at least four cards with distinct result handles are visible, their tails are uncached, all four read credits are free, and the reads are held at a test gate
- **THEN** reads are queued only for cards within one window of the view, the 4 in flight are for visible cards, and scrolling away drops the queued reads that left the range

### Requirement: App-owned scrolling
The transcript window SHALL follow the end while the user has not scrolled. PgUp, PgDn, Ctrl+Up, Ctrl+Down, Ctrl+Home, Ctrl+End and the mouse wheel SHALL scroll it. When scrolled up, arriving output SHALL NOT move the visible rows, and a `N lines below` marker SHALL count the rows below the last visible row. Ctrl+End or scrolling to the end SHALL resume following.

#### Scenario: Output while scrolled up
- **WHEN** the user scrolls up 40 lines from the end and the running step adds 10 lines
- **THEN** the visible rows are unchanged and the marker reads `50 lines below`

#### Scenario: Resize while scrolled
- **WHEN** the terminal width changes while scrolled up
- **THEN** the next frame begins wrapping at the saved anchor and processes at most 256 KiB of visible text, rows not yet wrapped show `…`, later frames finish the visible rows and then the rest in slices of at most 256 KiB, and the block that held the top visible row stays at the top throughout

#### Scenario: Resize inside a block larger than one slice
- **WHEN** the top visible row lies inside a 1 MiB block and the terminal width changes
- **THEN** the first frame wraps at most 256 KiB starting at the anchor and shows `…` for the visible rows it did not reach, each later frame wraps at most 256 KiB more, and the anchor row stays at the top until the block is fully rewrapped and after

#### Scenario: Resizes in a row
- **WHEN** the width changes three times before the first rewrap pass has finished
- **THEN** the passes for the first two widths stop, none of their wrapped lines are cached, and the view stays anchored to the same block

### Requirement: Bounded work in a visible frame
A frame SHALL process at most 256 KiB of text for visible rows; rows it did not reach show `…` and are filled in by later frames. Wrapping SHALL resume carrying its column and the cluster it stopped before, and background rewrapping SHALL visit at most 4,096 blocks per frame. A grapheme cluster SHALL be capped at 32 code points, and each code point past the cap starts its own cluster, drawn as a marker when it has no width.

#### Scenario: Combining marks in one cluster
- **WHEN** a block holds one ASCII base character followed by 524,288 copies of U+0301 (1 MiB of combining marks in UTF-8) and is scrolled into view
- **THEN** no frame processes more than 256 KiB of that block's text, the base and first 31 combining marks form the first cluster, the 32nd and every subsequent combining mark are drawn as separate markers, each unfinished wrapping slice advances its source offset, and once the visible rows have been processed they show text with no `…` placeholders

#### Scenario: Width change over many tiny blocks
- **WHEN** the width changes over a transcript of 200,000 one-character blocks while scrolled up, and a second width change arrives after three frames
- **THEN** each frame's background rewrap visits at most 4,096 blocks and 256 KiB, the anchor row stays at the top, the second width change restarts the rewrap from the anchor, and the rewrap completes after at most 49 frames from the restart

### Requirement: Transcript search and copy
Alt+/ SHALL open a search bar over the transcript text without changing the draft. Enter and Shift+Enter move to the next and previous match, and Esc closes it and restores the previous scroll position. The search SHALL stop at 10,000 matches and show `10000+`. Dragging with the mouse in the transcript SHALL select text, and releasing the button SHALL copy it to the system clipboard and show `copied <n> characters`.

#### Scenario: Search
- **WHEN** the user opens search and types `exit 1`, the searchable transcript contains exactly two occurrences of `exit 1`, one in each of two distinct blocks, and the scan completes
- **THEN** the window scrolls to the first match, the bar shows `1/2`, and Enter moves to the second

### Requirement: Search work per frame
The search SHALL scan at most 256 KiB of transcript text and visit at most 4,096 blocks per frame, resuming inside a larger block, and cancel the scan when the query changes or the bar closes.

#### Scenario: Query changes during a scan
- **WHEN** the user types another character while a search scan is in progress
- **THEN** the old scan stops and a new one starts for the new query

#### Scenario: Search in one large block
- **WHEN** the user searches for a word that is not in a transcript holding one 2,000-line block of 1 MiB
- **THEN** each frame scans at most 256 KiB, and the scan finishes over several frames with `0 matches`

#### Scenario: Many tiny blocks with no match
- **WHEN** the search for `retry` runs uninterrupted over a transcript of 200,000 blocks of one character each with no match
- **THEN** each frame visits at most 4,096 blocks and scans at most 256 KiB, and the scan completes after 49 frames with the bar at `0 matches`

#### Scenario: Query changes during a many-block scan
- **WHEN** the search for `retry` runs over the same transcript and the user types `x` between frames 1 and 2
- **THEN** the `retry` scan stops before frame 2, a new scan starts for `retryx`, no completion from the cancelled scan updates the bar, and every frame stays within the 4,096-block and 256 KiB limits

### Requirement: What search covers
Search SHALL cover the text the mirror holds, not card output, and the bar SHALL say `card output is not searched`.

#### Scenario: Match only in card output
- **WHEN** the word `segfault` appears only in an unfolded card's output, some of whose pages are cached
- **THEN** the search shows `0 matches` and `card output is not searched`, the same as when no page is cached

### Requirement: Search follows the transcript
Matches SHALL be keyed by block, revision and offset; a changed or removed block drops its matches and is rescanned if it remains, and a resync rescans all. Retained matches SHALL be the first 10,000 in transcript order: earlier blocks are rescanned before the saved frontier resumes, and later matches give way at the cap. A dropped selection moves to the next match, or the bar shows `match gone`.

#### Scenario: Streamed match gone at commit
- **WHEN** a completed, unsaturated search for `retry` has selected the only occurrence in a streamed block, the committed replacement contains none, and no other block changes
- **THEN** the match is dropped, the count goes down by one after the replacement is scanned, and the selection moves to the next match or the bar shows `match gone`

#### Scenario: Rewind removes the selected match
- **WHEN** the selected match is in step `s-00000014` and a rewind removes that step, followed by a resync
- **THEN** every match is dropped and found again by a rescan, none in the removed step, and Esc restores the nearest remaining block

#### Scenario: Text appended during a search
- **WHEN** a completed search shows `2/2` for `retry`, a new step appends exactly one occurrence of `retry`, and no existing block changes
- **THEN** the bar shows `2/3` once that block is scanned

#### Scenario: Saturated search loses matches
- **WHEN** a search stopped at 10,000 matches in blocks A and B with more in block C, and a committed update removes 1,000 matches from A
- **THEN** the scan resumes from its frontier into C, and the count returns to `10000+` when enough matches are found there

#### Scenario: Earlier block changes before the frontier
- **WHEN** a search for `retry` holds 9,900 matches in block A and 100 in block B with its frontier inside B and 400 more past it, and A changes revision to text holding 9,700 matches
- **THEN** A is rescanned before anything past the frontier, the scan then resumes in B, and the search ends with 9,700 matches in A, 300 in B and the bar at `10000+`

#### Scenario: Earlier replacement exceeds the cap
- **WHEN** the same search stands and A is replaced by text holding 10,500 matches
- **THEN** as A's rescan finds matches, B's 100 give way from the end, the search ends with 10,000 matches all in A and the frontier just after A's 10,000th, the count never exceeds 10,000, and no frame scans more than 256 KiB

### Requirement: Search frontier block changed
When the block holding a saturated search's frontier changes revision, the frontier SHALL move to that block's start, and the scan SHALL rescan the block before continuing, stopping inside it with a new frontier if the count reaches 10,000. When that block is removed, the frontier SHALL move to the start of the next block, or the scan ends. Slices SHALL stay at most 256 KiB per frame.

#### Scenario: Frontier block replaced by shorter text
- **WHEN** a search for `retry` stopped at 10,000 matches with 9,900 in block A and the frontier midway through block B, block C holds 500 more, the selected match is in A, and a committed update replaces B with shorter text holding 20 matches that ends before the old frontier offset
- **THEN** B's old matches are dropped, B is scanned once from its start and gives 20, the scan continues into C until the count reaches 10,000 and shows `10000+`, no match is counted twice, the selected match in A stays selected, and no frame scans more than 256 KiB

#### Scenario: Frontier block removed
- **WHEN** the same search stands and block B is removed without a resync
- **THEN** B's matches are dropped, the frontier moves to the start of C, the scan finds 100 matches in C and the bar shows `10000+`, the selected match in A stays selected, and no frame scans more than 256 KiB

#### Scenario: Replacement block saturates the search
- **WHEN** a search for `retry` holds 9,900 matches in block A and its frontier is in block B, B is replaced by text holding 500 matches, and later a committed update removes 200 matches from A
- **THEN** the rescan of B stops at its 100th match with the count at `10000+` and a new frontier inside B; after the update it resumes from that frontier, finds the next 200 matches in B, stops again at `10000+` with the frontier still inside B, scans nothing in block C, and counts no match twice

### Requirement: Search query size
A search query SHALL be at most 1 KiB of UTF-8; a longer one is refused with `search text too long (limit 1 KiB)`. Each slice after the first SHALL restart at most the query's byte length minus one before the previous slice ended, on a character boundary, so a crossing match is found once; a slice that is not the last, not stopped at saturation and not ended by the 4,096-block limit SHALL advance at least 261,118 bytes.

#### Scenario: Multibyte match across a slice boundary
- **WHEN** the query is `größe`, its only occurrence starts 2 bytes before the first slice boundary in a single 1 MiB block, and the scan runs uninterrupted
- **THEN** the occurrence is found exactly once, and the second slice ends at least 261,118 bytes after the first slice ended

#### Scenario: Multibyte match at the end of the transcript
- **WHEN** the query is `größe`, its only occurrence starts 2 bytes before the first slice boundary, and the transcript ends immediately after that occurrence
- **THEN** the second slice finds the occurrence exactly once and completes the scan with `1/1`, advancing 5 bytes beyond the first slice's end

#### Scenario: Longest query with both boundary adjustments
- **WHEN** the query is 1,024 bytes of UTF-8, a slice restarts the full 1,023 bytes before the previous slice ended, a four-byte character begins 3 bytes before that slice's 256 KiB byte limit, the block continues past that character, and the search is not saturated
- **THEN** the slice ends before that character, it advances exactly 261,118 bytes past the previous slice's end, and a match crossing either boundary is found exactly once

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
- **THEN** 2 s after the copy started the helper is killed, the write is abandoned, the dock shows `copy failed: timed out`, a waiting copy is dropped, and the next copy can run once the helper's exit is observed

### Requirement: Clipboard copy failures
A helper-backed copy SHALL report success only after its input was written and closed and the helper exited with status 0. A helper start failure, an input write or close failure (even after an observed exit), a nonzero exit, or the deadline passing while the payload is still being built SHALL each give a `copy failed: ...` notice. A live process SHALL be killed and owned until its exit is observed, a waiting copy SHALL start only once no process is owned.

#### Scenario: Helper fails to start
- **WHEN** starting `xclip` throws because the executable cannot be run, and another copy is waiting
- **THEN** the dock shows `copy failed: xclip could not start`, no success notice appears, and the waiting copy starts at once

#### Scenario: Broken input pipe while the helper runs
- **WHEN** writing the input fails with a broken pipe while the helper process is still running, another copy is waiting, and the killed helper exits 300 ms later
- **THEN** the dock shows `copy failed: clipboard helper did not accept the text`, the waiting copy does not start until the exit is observed, and at no time do two helpers run

#### Scenario: Input close fails after the helper exited

- **WHEN** a fake helper exits with status 0 and its exit is observed before the pending close of its input fails, and another copy is waiting
- **THEN** no success notice appears, the dock shows `copy failed: clipboard helper did not accept the text`, no kill is attempted, and the waiting copy starts at once

#### Scenario: Helper exits with a nonzero status
- **WHEN** the helper accepts the whole input and then exits with status 1
- **THEN** the dock shows `copy failed: clipboard helper exited with status 1` and no success notice

#### Scenario: Deadline passes while the payload is built
- **WHEN** on the `xclip` route the user selects 200,000 loaded, unchanged one-line blocks of 15 ASCII characters each, joined by line feeds into a 3,199,999-byte payload, the injected clock advances 100 ms per frame, and another copy is waiting before the 2 s deadline
- **THEN** at 2 s construction of the first payload stops, no helper is started for it and none of its text is handed over, the dock shows `copy failed: timed out`, and the waiting copy starts at once

#### Scenario: Input close still pending after a zero exit
- **WHEN** a fake helper exits with status 0 at 100 ms while the close of its input stays pending, another copy is waiting, the 2 s deadline passes, and the pending close fails at 3 s
- **THEN** at 2 s the dock shows `copy failed: timed out` once, no kill is attempted, the waiting copy starts at once, and the close failure at 3 s shows nothing and does not affect the new copy

### Requirement: Clipboard copy settles once
The first terminal outcome of a copy SHALL settle it exactly once: one notice, one release, and at most one start of the waiting copy. Later callbacks for the same operation SHALL only discharge remaining process ownership, with no further notice, release or start, except that observing the exit of a process still owned lets a waiting copy held only for that exit start.

#### Scenario: Input close fails after a nonzero exit settled the copy
- **WHEN** helper A exits with status 1 while its input close is pending, the client reports it and starts waiting copy B, and A's input close then fails
- **THEN** the dock keeps `copy failed: clipboard helper exited with status 1` with no second notice, and copy B is neither released nor restarted

#### Scenario: Killed helper outlives the deadline after an input failure
- **WHEN** helper A's input fails at 100 ms while another copy B waits, A is killed but has not exited at the 2 s deadline, and A exits at 3 s
- **THEN** A's copy shows only `copy failed: clipboard helper did not accept the text`, B is dropped at 2 s and never starts, a copy asked for at 2.5 s is refused with `copy failed: clipboard helper not responding`, and a copy asked for after 3 s starts a new helper

#### Scenario: Kill after an input failure exits nonzero
- **WHEN** writing helper A's input fails while A runs, the client kills A, another copy is waiting, and A then exits with status 143 from the kill
- **THEN** the only notice is `copy failed: clipboard helper did not accept the text`, the exit status is not reported, and the waiting copy starts once, after the exit is observed

#### Scenario: Helper start times out and then fails
- **WHEN** copy A''s `xclip` start is outstanding, copy B is waiting before A''s 2 s deadline, the deadline passes with no process, a copy C is asked for at 2.5 s, and A''s start fails at 3 s
- **THEN** at 2 s A shows `copy failed: timed out` and B is dropped; C is refused with `copy failed: clipboard helper not responding`; the start failure at 3 s shows no notice and B never starts; and a copy asked for after 3 s starts a new helper

### Requirement: Direct clipboard routes
A Win32 copy SHALL succeed only when `OpenClipboard`, `EmptyClipboard` and `SetClipboardData` succeed, with one `CloseClipboard` after every successful open. An OSC 52 copy SHALL succeed once the whole sequence is written to the terminal output. A failed transfer call SHALL give only a `copy failed: ...` notice, and release it; a failed OSC 52 write is recovered first. A failed `CloseClipboard` SHALL drop the waiting copy; after an escaped transfer its one notice SHALL keep both disclosures.

#### Scenario: Windows copy succeeds
- **WHEN** on Windows the user copies a selection and the clipboard adapter is configured to succeed on `OpenClipboard`, `EmptyClipboard`, `SetClipboardData` and `CloseClipboard`
- **THEN** the four calls occur in that order, `CloseClipboard` is called exactly once, no process is started, and the dock shows `copied <n> characters`

#### Scenario: Windows clipboard call fails
- **WHEN** on Windows `OpenClipboard` fails because another program holds the clipboard, or `SetClipboardData` fails after a successful open and `CloseClipboard` succeeds, and another copy is waiting
- **THEN** the dock shows `copy failed: the clipboard is busy or unavailable`, no success notice appears, `CloseClipboard` is called whenever the open succeeded, and the waiting copy starts at once

#### Scenario: OSC 52 write fails
- **WHEN** on the OSC 52 route the output reports failure for the write of the sequence, whatever it says about how much it took, another copy is waiting, and the fake output accepts the next write
- **THEN** the next output operation is the recovery write, then the dock shows `copy failed: could not write to the terminal` with no success notice, and the waiting copy starts only after the recovery write succeeded

#### Scenario: OSC 52 copy refused before the write
- **WHEN** on the OSC 52 route the payload passes the 1 MiB route limit, and another copy is waiting
- **THEN** no write is called and no recovery write follows, the dock shows `selection too large to copy (limit 1 MiB)`, and the waiting copy is the next output operation

#### Scenario: Windows clipboard not released
- **WHEN** on Windows the user copies text that needs no escaping, `OpenClipboard`, `EmptyClipboard` and `SetClipboardData` succeed, `CloseClipboard` fails, and another copy is waiting
- **THEN** the dock shows `copied <n> characters, but the clipboard was not released`, `SetClipboardData` is not called again, and the waiting copy is dropped with `copy dropped: the clipboard was not released`, never started

#### Scenario: Escaped Windows copy with failed release
- **WHEN** on Windows the user copies a loaded result line holding `before`, U+0000 and `after`, `OpenClipboard`, `EmptyClipboard` and `SetClipboardData` succeed, `CloseClipboard` fails, and another copy is waiting
- **THEN** the clipboard receives `before\u{0000}after` in full, the dock shows `copied 19 characters; control characters escaped, but the clipboard was not released`, `SetClipboardData` is not repeated, and the waiting copy is dropped with `copy dropped: the clipboard was not released`

#### Scenario: Windows transfer and release both fail
- **WHEN** on Windows `OpenClipboard` and `EmptyClipboard` succeed, `SetClipboardData` fails, `CloseClipboard` also fails, and another copy is waiting
- **THEN** the dock shows `copy failed: the clipboard is busy or unavailable and was not released`, nothing is reported as copied, `CloseClipboard` was attempted exactly once, `SetClipboardData` is not called again, and the waiting copy is dropped with `copy dropped: the clipboard was not released`, never started

### Requirement: Windows clipboard owner window
Each Win32 clipboard transaction SHALL create a message-only owner window in its own synchronous run, pass it to `OpenClipboard`, and attempt `DestroyWindow` exactly once in that run after every successful creation, whether or not the open succeeded; the clipboard SHALL never be opened with a null window. When the window cannot be created, no clipboard call SHALL be made, the notice is `copy failed: the clipboard is busy or unavailable`, and the waiting copy starts at once.

#### Scenario: Owner window passed to OpenClipboard
- **WHEN** on Windows the user copies a selection and the clipboard adapter succeeds on every call
- **THEN** `CreateWindowExW` with the `HWND_MESSAGE` parent runs before `OpenClipboard`, `OpenClipboard` receives that non-null window, `DestroyWindow` runs after `CloseClipboard` in the same synchronous run, and the dock shows `copied <n> characters`

#### Scenario: Owner window unavailable
- **WHEN** on Windows `CreateWindowExW` fails for a copy and another copy is waiting
- **THEN** none of `OpenClipboard`, `EmptyClipboard`, `SetClipboardData` and `CloseClipboard` is called, the dock shows `copy failed: the clipboard is busy or unavailable`, and the waiting copy starts at once

#### Scenario: Owner window destroyed after a failed open
- **WHEN** on Windows `CreateWindowExW` succeeds for a copy, `OpenClipboard` fails because another program holds the clipboard, and another copy is waiting
- **THEN** `DestroyWindow` is attempted exactly once for that window in the same synchronous run, before the waiting copy starts; `CloseClipboard`, `EmptyClipboard` and `SetClipboardData` are not called; and the dock shows `copy failed: the clipboard is busy or unavailable`

### Requirement: Windows clipboard release unresolved
After a failed `CloseClipboard` the Windows route SHALL stay unresolved until `CloseClipboard` succeeds on the recorded opening thread or `OpenClipboard` succeeds on another thread, and SHALL never close the old transaction from another thread. A later copy SHALL first make only that attempt for its thread; success resolves the route and continues the copy, and failure refuses it with `copy refused: the clipboard is still not released`.

#### Scenario: Fresh copy after a failed release
- **WHEN** on Windows a copy on fake thread 7 transferred its text, `CloseClipboard` failed, the operation was released, and the user then copies a new selection on fake thread 7 while the fake `CloseClipboard` keeps failing
- **THEN** the only clipboard call is one `CloseClipboard`, `OpenClipboard` is not called, and the dock shows `copy refused: the clipboard is still not released`

#### Scenario: Fresh copy after a failed transfer and release
- **WHEN** on Windows `SetClipboardData` and `CloseClipboard` both failed on fake thread 7, and the user then copies a new selection on fake thread 7 while the fake `CloseClipboard` now succeeds
- **THEN** the first clipboard call is `CloseClipboard`, then `OpenClipboard`, `EmptyClipboard`, `SetClipboardData` and `CloseClipboard` run for the new selection, and the dock shows `copied <n> characters`

#### Scenario: Later copy on another thread
- **WHEN** on Windows `CloseClipboard` failed on fake thread 7, a later copy runs on fake thread 9 where the fake `OpenClipboard` fails, and a copy after that runs on thread 9 where `OpenClipboard` succeeds
- **THEN** the recorded thread ids are 7, then 9 and 9; the first later copy calls only `OpenClipboard` and shows `copy refused: the clipboard is still not released`; the next calls `OpenClipboard`, `EmptyClipboard`, `SetClipboardData` and `CloseClipboard` and shows `copied <n> characters`; `CloseClipboard` is never called on thread 9 for the old transaction

### Requirement: Partial OSC 52 write recovery
An OSC 52 write the output reports as failed, however much it took, SHALL be followed, before any other output or copy, by the complete recovery write: `CAN`, then `ESC \`, the rendering baseline and a full repaint. If that recovery write fails, the client SHALL write nothing more to that output, drop the waiting copy, and shut down with a nonzero exit status, reporting `terminal output failed` on standard error only when it is not the same terminal.

#### Scenario: Partial OSC 52 write recovered
- **WHEN** a fake output accepts the OSC 52 introducer and part of the payload, then fails, accepts the next write, and another copy is waiting
- **THEN** the next write is the recovery write (`CAN`, `ESC \`, the reset baseline and a full repaint), the dock shows `copy failed: could not write to the terminal`, and the waiting copy starts only after the recovery write was accepted

#### Scenario: Partial OSC 52 write with failed recovery
- **WHEN** a fake output accepts part of an OSC 52 sequence, fails, and also fails the complete recovery write that begins with `CAN`, while another copy is waiting and standard error is a separate pipe
- **THEN** no further frame, notice or copy is written to that output, the waiting copy is dropped, shutdown runs, the client exits with a nonzero status, and standard error holds `terminal output failed`

### Requirement: Stalled OSC 52 write
An OSC 52 write still outstanding at the copy's 2 s deadline SHALL settle the copy with `copy timed out; the terminal may still apply it` and drop the waiting copy. Until that write settles, the client SHALL write nothing behind it, no frame, recovery write or copy, and SHALL refuse new copies with `copy failed: terminal output not responding`. Its late success SHALL report nothing and start no copy; its late failure SHALL get only the recovery write.

#### Scenario: OSC 52 write outstanding at the deadline
- **WHEN** on the OSC 52 route with no shutdown underway, copy A starts at 0 ms on the fake clock and submits its write at 100 ms, the fake output accepts a prefix of the sequence and holds the rest, copy B enters the waiting slot at 200 ms, the clock reaches 2,000 ms, copy C is asked for at 2,500 ms, and the held write completes successfully at 4,000 ms
- **THEN** at 2,000 ms A is settled with `copy timed out; the terminal may still apply it` and B is dropped with `copy dropped: terminal output not responding`; C is refused with `copy failed: terminal output not responding`; after the output accepts the initial prefix, the client submits no further write before the held write completes at 4,000 ms; after the completion no success notice is shown, neither B nor C starts, and the next write is a full repaint

#### Scenario: Stalled OSC 52 write fails late
- **WHEN** the same setup holds, but the held write fails at 4,000 ms and the output accepts the next write
- **THEN** the next write is the complete recovery write (`CAN`, `ESC \`, the rendering baseline and a full repaint), no further copy notice is shown, and neither B nor C starts

### Requirement: Stalled OSC 52 recovery write
When an OSC 52 write has failed and its recovery write is still outstanding at the copy's 2 s deadline, the copy SHALL settle once with `copy failed: could not write to the terminal`, the waiting copy SHALL be dropped, and the client SHALL write nothing behind the recovery write and refuse new copies until it settles. A late success SHALL resume rendering with no second notice and start no copy; a late failure SHALL give the output up and shut down.

#### Scenario: Recovery write outstanding at the deadline
- **WHEN** on the OSC 52 route with no shutdown underway, copy A starts at 0 ms on the fake clock, its write fails after a partial prefix at 100 ms, the recovery write is submitted and held, copy B enters the waiting slot at 200 ms, the clock reaches 2,000 ms, copy C is asked for at 2,500 ms, and the held recovery write completes successfully at 4,000 ms
- **THEN** at 2,000 ms A is settled once with `copy failed: could not write to the terminal` and B is dropped with `copy dropped: terminal output not responding`; C is refused with `copy failed: terminal output not responding`; the client submits no write after the recovery write before 4,000 ms; after the completion rendering resumes, no second notice for A is shown, and neither B nor C starts

#### Scenario: Recovery write fails after the deadline
- **WHEN** the same setup holds, but the held recovery write fails at 4,000 ms while standard error is a separate pipe
- **THEN** no write is submitted behind the recovery write, no further frame, notice or copy is written to that output, shutdown runs, the client exits with a nonzero status, and standard error holds `terminal output failed`

### Requirement: Copied text bounded
A copy SHALL take only text the client holds, at most 4 MiB, or 1 MiB on the OSC 52 route, built at most 256 KiB and 4,096 blocks per frame, and SHALL send no `result` read. The selection SHALL be held as two endpoints and the mirror generation, invalidated by revision changes between them. Nothing SHALL be copied when part of it is not loaded, it is over the limit, or it changed before the handoff to the route; after the handoff the payload is fixed.

#### Scenario: Selection over the limit
- **WHEN** on the `xclip` route the user drags across 6 MiB of transcript text and releases the button
- **THEN** nothing is copied and the dock shows `selection too large to copy (limit 4 MiB)`

#### Scenario: Selection with an unloaded page
- **WHEN** a selection spans an unfolded card one of whose pages was evicted
- **THEN** no `result` read is sent, nothing is copied, and the dock shows `copy failed: part of the selection is not loaded`

#### Scenario: Waiting copy after a resync
- **WHEN** a copy is waiting behind a running one and a resync raises the mirror generation before it starts
- **THEN** nothing is copied for it and the dock shows `copy failed: the selection changed`

#### Scenario: Selection over many short blocks
- **WHEN** on the `xclip` route the user selects across 200,000 one-line blocks, each 15 ASCII characters, joined by line feeds into a 3,199,999-byte payload (so any 4,096 consecutive blocks hold at most 64 KiB), the injected clock advances 16 ms per frame, and the fake helper starts at once, accepts all input without blocking and exits with status 0 100 ms after its input is closed
- **THEN** the payload is built in 49 frames (784 ms), no frame visits more than 4,096 blocks or 256 KiB of text for the copy, the helper finishes before the 2 s deadline, and the clipboard receives exactly 3,199,999 bytes, equal to the selected blocks joined by line feeds

#### Scenario: Resync while the helper starts
- **WHEN** the text is built, starting `xclip` is held at a test gate, a resync arrives at 100 ms, and the gate releases a successfully started helper at 200 ms, before the 2 s deadline
- **THEN** nothing is written to the helper, it is killed, and the dock shows `copy failed: the selection changed`

#### Scenario: Resync after the handoff
- **WHEN** on the `xclip` route the helper has accepted the selected plain ASCII text, a resync arrives before its input closes, the input then closes successfully, and the helper exits with status 0 before the 2 s deadline
- **THEN** the copy completes with the text as selected before the resync, the helper is not killed, and the dock shows `copied <n> characters`

#### Scenario: Over the OSC 52 limit
- **WHEN** a 2 MiB selection is copied on the OSC 52 route
- **THEN** nothing is copied and the dock shows `selection too large to copy (limit 1 MiB)`

#### Scenario: Streamed text committed during a copy
- **WHEN** a 3 MiB copy is being built over several frames and a selected block's streamed text is replaced by its committed text
- **THEN** the copy stops, nothing is copied, and the dock shows `copy failed: the selection changed`

### Requirement: Replies matched by kind
The client SHALL give each `result` read and `dismiss` a fresh id `c<run>-<n>` (16 random hex digits per client run, then a growing counter) and match their replies by id alone. It SHALL keep at most one `answer`, one `interrupt` and one `select` in flight and match replies and errors addressed to that type to that one, never to a read.

#### Scenario: Refused grant answer during reads
- **WHEN** two reads hold credits and the engine refuses the user's grant answer with an error addressed to `answer`
- **THEN** the refusal is shown in the active prompt, which stays open, and both reads keep their credits and are applied when they arrive

#### Scenario: Accepted answer during reads
- **WHEN** a read holds a credit and the reply to the user's answer arrives addressed to `answer`
- **THEN** the prompt is settled and closed, and the read keeps its credit

#### Scenario: Refused selection during reads
- **WHEN** an effort selection is pending with two reads holding credits and a message waiting, an unrelated unaddressed error arrives, then the refusal addressed to `select`
- **THEN** the unaddressed error settles nothing, the refusal settles the selection and is shown, the waiting message is handled by the refused-selection rule only after that, and both reads keep their credits

#### Scenario: Interrupt failure
- **WHEN** an interrupt is refused with an error addressed to `interrupt`, and a later exchange runs
- **THEN** the failure is shown, the interrupt slot is free, and Esc interrupts the later exchange

#### Scenario: Generated read ids
- **WHEN** the client sends three reads in one run and two more after a restart
- **THEN** all five ids have the form `c<16 hex digits>-<n>`, the first three share a run token, and no two are equal

#### Scenario: Dismiss id never a command name
- **WHEN** the client dismisses a dropped steer while an `interrupt` is in flight
- **THEN** the `dismiss` carries a fresh `c<run>-<n>` id, never a command type name such as `interrupt`, its reply settles only the dismiss, and the interrupt is never held back by it

### Requirement: One answer slot
One slot field SHALL be the only authority for whether an answer is in flight. Removing, withdrawing or promoting a prompt SHALL NOT clear it; the line client's prompt state SHALL keep its own behaviour.

#### Scenario: Prompt model removal keeps the slot
- **WHEN** the fullscreen prompt model removes prompt A, whose answer is in flight, and promotes B
- **THEN** the slot still holds A's answer, and an attempt to send an answer for B is refused with `waiting for the previous answer`

### Requirement: Answer slot outlives a withdrawn prompt
The answer slot SHALL stay with a sent answer until its reply or refusal arrives, through its prompt's withdrawal and any live resync; only connection loss SHALL free it. Until then every action that would send the active prompt's answer SHALL be refused with `waiting for the previous answer`; choosing `type an answer` and typing SHALL stay available, the text staying in its editor. A reply or refusal for a withdrawn prompt SHALL settle only its slot and SHALL NOT be shown.

#### Scenario: Withdrawn after answering
- **WHEN** prompt A is answered, the engine withdraws A before handling the answer, B becomes active, the user types an answer to B and presses Enter, and then A's refusal `question withdrawn` arrives addressed to `answer`
- **THEN** Enter is refused with `waiting for the previous answer` and B's text stays in its editor, the refusal frees the slot and shows nothing on B, and the next Enter sends B's answer once

#### Scenario: Entering the editor while waiting
- **WHEN** A's answer is outstanding, A is withdrawn, B opens with `main`, `dev` and `type an answer`, the user chooses `type an answer`, types `staging` and presses Enter, then A's refusal arrives and the user presses Enter again
- **THEN** the editor opens, the first Enter is refused with `waiting for the previous answer`, and the second sends `answer` `staging` exactly once

#### Scenario: Next prompt withdrawn while waiting
- **WHEN** A's answer is outstanding, A is withdrawn, the user types into B, B is withdrawn, C becomes active and the user types into C, then A's refusal arrives
- **THEN** nothing of B's is ever sent, B's text is discarded and its charge released when B is withdrawn, C's answer editor starts empty, and C's answer is sent once, on the Enter after the slot is free

#### Scenario: Resync while the slot is held
- **WHEN** A's answer is outstanding and A has been withdrawn, a resync arrives, then A's refusal
- **THEN** the slot stays A's through the resync, B's submit is refused until the refusal arrives, and is accepted after it

#### Scenario: Exit while the slot is held
- **WHEN** A's answer is outstanding, the user has typed an answer to B, quits, and A's reply arrives during shutdown
- **THEN** B's answer is never sent and appears once under `answer, not sent` in the exit printout, apart from the set-aside draft

### Requirement: Clipboard text representation
A selection's endpoints SHALL map to whole source characters, never splitting a tab or marker. The clipboard SHALL receive the selected source text exactly unless it holds a character drawn as a marker in its field kind (in single-line kinds, tab and line feed too); then the whole payload SHALL use the plain escaped form (`\u{XXXX}`, literal backslashes doubled) and the notice SHALL say `control characters escaped`. Route limits SHALL apply to the bytes handed over.

#### Scenario: Embedded NUL on Windows
- **WHEN** on Windows the user copies a loaded result line holding `before`, U+0000 and `after`, and `OpenClipboard`, `EmptyClipboard`, `SetClipboardData` and `CloseClipboard` all succeed
- **THEN** the clipboard receives `before\u{0000}after` in full, and the dock shows `copied 19 characters; control characters escaped`

#### Scenario: Literal marker text beside a real control character
- **WHEN** the selection holds a real ESC and the literal text `\u{1B}`
- **THEN** the clipboard receives `\u{001B}` for the ESC and `\\u{1B}` for the literal text, so the two differ

#### Scenario: Tab in a tool argument
- **WHEN** the user copies a tool-card argument holding `a`, a tab, `b\c`
- **THEN** the tab was drawn as a marker, so the clipboard receives `a\u{0009}b\\c`, the notice says `control characters escaped`, and the limit is checked on those 13 bytes

#### Scenario: Line feed in a tool argument
- **WHEN** the user copies a single-line tool argument holding `x`, a line feed and `y`
- **THEN** the clipboard receives `x\u{000A}y` and the notice says `control characters escaped`

#### Scenario: Selection ending inside an expanded tab
- **WHEN** a selection ends on the second of the four cells a tab expands to, in text with no control characters
- **THEN** the tab is included as one tab character and the text is copied exactly

### Requirement: Clipboard helper owned until exit
Ordinarily one copy SHALL run and one more MAY wait, a newer one replacing it. Once a timeout kills the helper, or the kill fails, the client SHALL drop the waiting copy, own the helper until it observes its exit, and refuse every new copy with `copy failed: clipboard helper not responding` until then, including after a failed kill. Shutdown SHALL wait for owned helpers under one 1 s guard.

#### Scenario: Kill fails, helper exits later
- **WHEN** a helper times out, the kill fails, the user copies again, and 1 s later the helper exits on its own
- **THEN** the copy before the exit is refused with `copy failed: clipboard helper not responding`, the next copy after the exit starts a new helper, and at no time do two helpers run

#### Scenario: Timed-out helper slow to exit
- **WHEN** a helper blocks on its input past the 2 s deadline, is killed, and has not exited when the user copies again 1 s later
- **THEN** the new copy is refused with `copy failed: clipboard helper not responding`, and once the exit is observed the next copy starts a helper

### Requirement: Clipboard provider outlives the helper
The client SHALL own the launched clipboard helper process until it observes its exit and SHALL start the next helper only after that. It SHALL NOT track or kill the background provider that serves the selection. A helper route SHALL be used only where G2 qualified that an earlier copy cannot replace a newer one on it; elsewhere copy SHALL show the copy-unavailable notice.

#### Scenario: Next helper waits for the launched process
- **WHEN** a fake helper reads its input, leaves a background child running and exits after 300 ms, and the user copies again 100 ms after the first copy started
- **THEN** the second helper starts only after the first launched process's exit is observed, and the background child is neither killed nor waited for

#### Scenario: Copy after a helper killed past the handoff
- **WHEN** a helper times out after the client handed over its input and is killed, its exit is observed, and the user copies again
- **THEN** the first copy reports `copy failed: timed out`, and the second copy starts a new helper with the new text

#### Scenario: Helper route not qualified
- **WHEN** G2 recorded that on the selected helper route an earlier provider took the selection after a newer copy
- **THEN** the client does not start that helper and the dock shows `copy unavailable: hold Shift while selecting to use the terminal's own selection`

### Requirement: Clipboard start at shutdown
When shutdown starts while a clipboard helper is still being started, its process SHALL be killed when it appears and never written to. When the shared 1 s guard fires, shutdown SHALL note `clipboard helper start did not finish; it may still run` if the start is still outstanding, or `clipboard helper did not exit; it may still run` if the process appeared but its exit remains unobserved. The guard SHALL NOT restart, and shutdown SHALL then give up the helper unwritten.

#### Scenario: Shutdown during a slow start
- **WHEN** the user quits while starting `xclip` takes 500 ms
- **THEN** the terminal is restored, the `xclip` process is killed when it appears with no input written, and the exit code is unaffected

#### Scenario: Helper start completes after the guard
- **WHEN** the user quits while starting `xclip` takes 3 s, held at a test gate
- **THEN** after the 1 s guard the note is printed, the client exits, and when the gate releases the start no text has been written to the helper

#### Scenario: Helper appears during the shutdown guard and does not exit
- **WHEN** the user quits while a helper start is outstanding, the process appears 400 ms into the 1 s guard, is killed, and has not exited when the guard expires
- **THEN** the note is `clipboard helper did not exit; it may still run`, not the start note, and the guard ends 1 s after it started, not restarted when the process appeared

### Requirement: Layered Esc
Esc SHALL close the innermost open layer, in order: the completion popup, an overlay (`/sense`, help, search, picker, prompt detail), an open permission prompt (answering `deny`), then the running turn (sending `interrupt`). It SHALL do one of these per press. While an earlier answer holds the answer slot, Esc on a permission prompt SHALL send nothing, show `waiting for the previous answer` and leave it open. With none open and no turn running, Esc SHALL do nothing.

#### Scenario: Esc while the answer slot is held
- **WHEN** A's answer is outstanding, A is withdrawn, armed permission prompt B is active during a turn, the user presses Esc, A's refusal arrives, and the user presses Esc again
- **THEN** the first press sends nothing and shows `waiting for the previous answer`, the second sends `answer` `deny` for B, and no `interrupt` is sent

#### Scenario: Numbered deny while the answer slot is held
- **WHEN** A's answer is outstanding, A is withdrawn, long-target permission prompt B is armed, and the user presses B's `deny` number before A's refusal arrives and again after it
- **THEN** the first press sends nothing and shows `waiting for the previous answer`, and the second sends `answer` `deny` once

#### Scenario: Overlay over a running turn
- **WHEN** `/sense` is open while a turn runs and the user presses Esc twice
- **THEN** the first press closes `/sense`, and the second sends `interrupt`

#### Scenario: Permission prompt open
- **WHEN** a permission prompt is open and the user presses Esc
- **THEN** `answer` `deny` is sent for it and no `interrupt` is sent

### Requirement: One interrupt in flight
While an `interrupt` is in flight, another Esc or Ctrl+C that would interrupt SHALL send nothing and SHALL NOT be deferred. The watched submit SHALL stay marked `interrupted`. The slot SHALL be freed only by the interrupt's reply, its refusal or failure, or connection loss.

#### Scenario: Repeated Esc
- **WHEN** a turn runs and the user presses Esc three times before the interrupt reply arrives
- **THEN** exactly one `interrupt` is sent, and after the reply no further interrupt is sent

#### Scenario: Esc then Ctrl+C
- **WHEN** a turn runs, the user presses Esc and then, before the reply, Ctrl+C with an empty draft
- **THEN** exactly one `interrupt` is sent

#### Scenario: Delayed interrupt failure then a new exchange
- **WHEN** Esc sends `interrupt`, a second Esc sends nothing, the failure addressed to `interrupt` arrives after the exchange ended, and a new exchange then runs
- **THEN** the failure is shown, the earlier submit stays `interrupted`, nothing is sent to the new exchange until the user presses Esc, and that Esc sends one `interrupt`

### Requirement: Ctrl+C by layer
Ctrl+C SHALL act on the first of these that applies: close an open overlay; clear a non-empty typed answer; clear a non-empty draft while the ordinary composer owns input, which a later Up on an empty draft restores (a set-aside draft is never cleared); send `interrupt` while a turn runs; otherwise show `Ctrl+D or /quit exits`. Ctrl+C SHALL NOT answer a prompt.

#### Scenario: Ctrl+C in the answer editor
- **WHEN** a turn runs, the draft holds `fix the parser`, the user opens a question's answer editor, types `main` and presses Ctrl+C twice, and the question is then withdrawn
- **THEN** the first press clears `main`, the second sends exactly one `interrupt`, and after the withdrawal the draft holds `fix the parser`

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
The reader SHALL stamp each segment with its acquisition time on the clock both isolates read, and the frame loop SHALL keep a ring of the last 64 frames with the time each write finished. A key SHALL take the time of the segment holding its first byte and count against the last frame written before that time; a key older than the ring, or from a read marked `after stall`, counts for no frame.

#### Scenario: Overlay opened over a prompt
- **WHEN** the user opens the detail view over a drawn prompt and closes it
- **THEN** a new arming epoch starts, and keys count only from 300 ms after the prompt's first frame in it, with no message sent from the frame loop to the reader

#### Scenario: Main isolate stalled when Enter arrives
- **WHEN** the reader acquires Enter 100 ms after the prompt's first drawn frame and the main isolate processes it 500 ms later
- **THEN** no answer is sent, because the key's acquisition time is under 300 ms after that frame

#### Scenario: Key split across reads at the boundary
- **WHEN** the first byte of a win32-input-mode Enter is acquired 290 ms after the prompt's first frame and its last byte at 310 ms
- **THEN** no answer is sent

#### Scenario: Key acquired before the overlay closed
- **WHEN** the user closes the detail view and a digit is acquired before the write of the next frame that draws the prompt finished
- **THEN** the digit does not count for the prompt

#### Scenario: Long idle with frame activity
- **WHEN** a prompt has been drawn, the working row redraws 2,000 frames over 10 minutes, and then Enter is acquired
- **THEN** the answer is sent, and the frame ring has held at most 64 entries throughout

#### Scenario: Enter in the last batch before the handoff fills
- **WHEN** Enter is in the fourth unacknowledged batch, acquired 400 ms after the prompt's first frame, and the main isolate processes it 2 s later
- **THEN** the answer is sent, because its acquisition time is what counts

#### Scenario: Enter waiting in the terminal during a stall
- **WHEN** credit is exhausted, Enter is typed while the prompt is drawn, and it is acquired in the first read after credit returns
- **THEN** no answer is sent, and an Enter acquired after the terminal's input was seen empty answers the prompt

#### Scenario: Enter deep in a backlog
- **WHEN** credit is exhausted while 1,300 console records accumulate, the prompt is drawn and 300 ms pass, and Enter is in the third read after credit returns
- **THEN** no answer is sent

#### Scenario: Held ESC across the arming boundary
- **WHEN** the reader acquires the `ESC` of a win32-input-mode Enter 290 ms after the prompt's first frame and holds it, and acquires the rest at 310 ms
- **THEN** no answer is sent

#### Scenario: Held ESC across an overlay epoch
- **WHEN** the reader holds an `ESC` acquired before the detail view closed, and its timeout or continuation arrives after the next frame drew the prompt
- **THEN** the key does not count for the prompt

#### Scenario: Esc timeout after the cutoff
- **WHEN** a lone `ESC` is acquired 280 ms after the prompt's first frame and its `esc-timeout` is sent at 330 ms
- **THEN** no `deny` is sent, because the key takes 280 ms

### Requirement: Inspection before allowing a long target
When a prompt's target did not fit its rows, choosing an allow choice SHALL do nothing until written detail-view frames for the same prompt id, target revision and width have together drawn every target row: the command or path and, for a session grant, the `program` and `in` rows. A new revision, a width change or a new prompt SHALL clear that record. Esc and choosing `deny` SHALL need the arming delay and a free answer slot, not the detail view.

#### Scenario: Detail view closed before it was drawn
- **WHEN** the user presses Ctrl+O and then Esc before the next frame is written, and 400 ms after the prompt is drawn again chooses `allow-session`
- **THEN** nothing is sent, and the prompt still shows `target continues (Ctrl+O)`

#### Scenario: Detail view drawn, then allow
- **WHEN** a frame showing the detail view is written with the whole target in it, the user closes it, and 400 ms after the prompt's next drawn frame chooses `allow-session`
- **THEN** the answer is sent

#### Scenario: Target longer than the detail view, closed early
- **WHEN** at 60×12 a `bash` target wraps to 20 rows with `program` and `in` after the command, the user opens the detail view, a frame draws its first screen, and the user closes it and chooses `allow-session` 400 ms after the prompt is drawn again
- **THEN** nothing is sent, because the `program` and `in` rows were never drawn

#### Scenario: Target longer than the detail view, scrolled through
- **WHEN** with the same target the user scrolls the detail view so that written frames draw every row, closes it, and chooses `allow-session` 400 ms after the prompt is drawn again
- **THEN** the answer is sent

#### Scenario: Target revised after inspection
- **WHEN** the user has scrolled through the whole target and the prompt's target revision changes before the choice
- **THEN** the allow choices are disarmed again until frames for the new revision have drawn every row

#### Scenario: Deny without inspection
- **WHEN** a `bash` prompt's command does not fit, the user has not opened the detail view, and presses Esc 400 ms after the prompt was drawn
- **THEN** `answer` `deny` is sent

### Requirement: Full grant table beside the scope
When a prompt's `grant` carries `table: full`, the prompt's title row SHALL end with `· table full`, which shortening the title SHALL NOT remove, and the session choice row SHALL keep exactly the scope text it shows with a free table, at every supported size.

#### Scenario: Command prefix with a full table at the minimum size
- **WHEN** at 60×12 a `bash` prompt whose `grant` carries `table: full` is open and the user selects `session`
- **THEN** the choice row shows the same prefix or exact form, word count and `any workspace dir` as with a free table, and the title row ends with `· table full`

#### Scenario: File grant with a full table at the minimum size
- **WHEN** at 60×12 a `write` prompt for `lib/src/client/render/transcript_view.dart` whose `grant` carries `table: full` is open and the user selects `session`
- **THEN** the choice row shows `session · write lib/src/…/transcript_view.dart` and the title row ends with `· table full`

### Requirement: Compact session scope
When a command's session scope does not fit the choice row's content width (D8) even with its words cut, the client SHALL draw `session · prefix <n>/<m> · any workspace dir: …` or `session · exact <m> · any workspace dir: …`, counts in full, when that fits, accepting `allow-session` only after a written frame drew it; otherwise it SHALL draw `session · scope too long to show; widen the terminal` and refuse the session choice, keeping once and deny.

#### Scenario: Huge prefix with a full table at the minimum size
- **WHEN** at 60×12 a `bash` prompt with a 100,001-word argv and `table: full` is open, every target row has been drawn, the arming delay has passed, and the user selects `session` with a 100,000-word prefix
- **THEN** the whole row reads `▸ 2 session · prefix 100000/100001 · any workspace dir: …` within the content width, the title ends with `· table full`, and Enter sends nothing until a frame has drawn that row

#### Scenario: Compact form too long at the minimum size
- **WHEN** at 60×12 a `bash` prompt whose argv has 100,000,001 words is open and the user selects `session` with a 100,000,000-word prefix
- **THEN** the row reads `session · scope too long to show; widen the terminal`, Enter on it sends nothing and shows that notice, and `once` and `deny` stay available

### Requirement: Session scope in the choice row
While `allow-session` is selected for a command, the choice row SHALL read `session · prefix <n> of <m> words · any workspace dir: <words>` for a prefix grant and `session · exact <m> words · any workspace dir: <words>` for an exact grant, the words cut with `…` when they do not fit, at every size including 60×12, except as Compact session scope provides. For a file grant it SHALL read `session · <tool> <path>`, the path cut in the middle with `…`; a cut path is a target that did not fit.

#### Scenario: Directory scope disclosed
- **WHEN** a `dart test` prompt runs in `packages/a` and the user selects `session`, even after lengthening to an exact grant
- **THEN** the choice row reads `any workspace dir`, the `in` line names `packages/a`, and Enter counts only after a frame drew both

#### Scenario: Exact grant at the minimum size
- **WHEN** at 60×12 the user has inspected a `dart test a.dart` prompt, selects `session` and lengthens it to all 3 words
- **THEN** Enter sends nothing until a frame has drawn `session · exact 3 words · any workspace dir: dart test a.dart` (the words cut with `…` if they do not fit), and then sends `allow-session` with the exact grant

#### Scenario: File grant at the minimum size
- **WHEN** at 60×12 a `write` prompt for `lib/src/client/render/transcript_view.dart` is open, written detail-view frames have drawn every target row, the view was closed and the new arming delay has passed, and the user presses Right from `once` to `session`
- **THEN** Enter sends nothing until a frame has drawn `session · write lib/src/…/transcript_view.dart`, and then sends `allow-session`

#### Scenario: Prefix changed after inspection at the minimum size
- **WHEN** at 60×12 written detail-view frames have drawn every target row, the view was closed and the new arming delay has passed, and the user selects `session` and presses Right to lengthen the prefix from 2 to 3 of 6 words
- **THEN** Enter sends nothing until a frame has drawn `prefix 3 of 6 words`, and then sends `allow-session` with that prefix

### Requirement: Allow confirmed as shown
Enter or a digit that would send an allow choice SHALL count only when the last frame written before the key's acquisition time drew that same choice with the same grant kind and prefix. Esc and `deny` SHALL NOT need it.

#### Scenario: Prefix shortened and confirmed in one batch
- **WHEN** the drawn prompt shows an exact session grant for `dart test a.dart`, and one acquired batch holds Left, which shortens it to the prefix `dart test`, and Enter
- **THEN** nothing is sent; after a frame shows `dart test`, a later Enter sends `allow-session` with that prefix

#### Scenario: Choice changed and confirmed in one batch
- **WHEN** the drawn prompt has `allow` selected, and one batch holds Down, which selects `allow-session`, and Enter
- **THEN** nothing is sent until a frame shows `allow-session` selected

#### Scenario: Digit for a choice not yet shown
- **WHEN** one batch holds Right, which lengthens the drawn prefix `dart test` to `dart test a.dart`, and the digit of `allow-session`
- **THEN** nothing is sent until a frame shows the longer prefix

### Requirement: Grant program shown
A `bash` prompt offering `allow-session` SHALL show the canonical program path and the working directory from its `grant` item as part of its target, both subject to the target-visibility rule and shown in the detail view.

#### Scenario: Two installations of one program
- **WHEN** the engine offers a session grant for `dart test a.dart` with program `/opt/sdk-b/bin/dart` while `/opt/sdk-a/bin/dart` also exists
- **THEN** the prompt shows `program /opt/sdk-b/bin/dart` and `in` with the `directory` from the grant item before the choices

#### Scenario: Call without a working directory
- **WHEN** a `bash` call gives no `cwd` and its prompt offers a session grant whose `directory` is `/srv/src/kehai`
- **THEN** the prompt shows `in /srv/src/kehai`, taken from the grant item

### Requirement: Prompt detail and free-text answers
A prompt's target SHALL never be cut silently: what does not fit shows `target continues (Ctrl+O)`. With a prompt open, Ctrl+O SHALL open a prompt detail overlay showing the whole target, input and preview, scrollable, and closing it returns to the prompt unanswered.

#### Scenario: Long input
- **WHEN** a `write` prompt has a 300-line preview in a 30-row terminal and the user presses Ctrl+O
- **THEN** the detail overlay shows the whole preview, scrollable, and Esc returns to the prompt with nothing answered

### Requirement: Answer allowance
The answer buffer SHALL have its own 64 KiB allowance; only its bytes beyond that SHALL count against the shared 4 MiB editing budget. Opening the answer editor and typing an answer within the allowance SHALL never be refused for budget, and SHALL clear or move no other text.

#### Scenario: Allowance boundary
- **WHEN** the draft and queue hold exactly 4 MiB with no cleared-draft slot, the user types an answer of exactly 65,536 bytes, then types one more byte
- **THEN** the 65,536 bytes are accepted, the extra byte is refused with a notice naming the limit, and neither the answer nor the draft changes

#### Scenario: Answering with a full budget
- **WHEN** a turn runs, the draft and queue hold exactly 4 MiB with no cleared-draft slot, a free-text question opens, and the user chooses `type an answer`, types `yes` and presses Enter
- **THEN** `answer` `yes` is sent once, the draft and queue are unchanged, no `interrupt` is sent, and the exchange continues

### Requirement: Withdrawn answer discarded
Outside shutdown, withdrawing a prompt SHALL discard its unsent typed answer and release its charge; the next prompt's answer editor SHALL start empty.

#### Scenario: Question withdrawn while typing
- **WHEN** the user has typed `use main` as an answer and the engine withdraws the question, then another question with free text opens and the user chooses `type an answer`
- **THEN** `use main` is not sent, the set-aside draft is back, and the new answer editor is empty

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
The answer editor SHALL edit a buffer separate from the set-aside draft. The set-aside draft SHALL count against the 4 MiB editing budget, and the answer only beyond its own allowance. Text returned while the answer editor is open SHALL go to the front of the set-aside draft, never into the answer.

#### Scenario: Near-full draft set aside
- **WHEN** the draft holds 3.9 MiB, the user chooses `type an answer` and pastes 300 KiB
- **THEN** the paste is refused with a notice, and the draft is unchanged when the editor closes

#### Scenario: Steer returned while answering
- **WHEN** the user is typing the answer `main` and a steer `use the fake clock` is refused
- **THEN** the answer is still `main`, and after the editor closes the draft starts with `use the fake clock`

### Requirement: Interrupt cancels automatic dispatch
When the user interrupts, the client SHALL mark the watched submit `interrupted` in the same step that sends `interrupt`. It SHALL never dispatch that submit's queue automatically. When the outcome is applied, the queue SHALL move to the front of the draft unless shutdown has started, in which case it remains queued for the exit printout.

#### Scenario: Interrupt while the end record flushes
- **WHEN** two messages are queued, the engine has queued the exchange-end record `done`, its flush is held, and the user interrupts
- **THEN** the engine replies `running: true`, nothing is submitted, and both messages remain queued
- **WHEN** the flush is released and the request completion with outcome `done` arrives
- **THEN** nothing is submitted and both messages move to the draft

#### Scenario: Interrupt while the request completion flushes
- **WHEN** two messages are queued, the exchange-end record `done` is committed, the request-completion flush is held, and the user interrupts
- **THEN** the engine replies `running: true`, nothing is submitted, and both messages remain queued
- **WHEN** the flush is released and the request completion with outcome `done` arrives
- **THEN** nothing is submitted and both messages move to the draft

#### Scenario: Done learned from a snapshot after an interrupt
- **WHEN** the user interrupts, the update stream is replaced by a resync, and the snapshot shows the request completed with outcome `done`
- **THEN** nothing is submitted, and the queue is in the draft once that snapshot is applied

#### Scenario: Interrupted completion during shutdown
- **WHEN** the queue holds `B`, the draft is empty, the user interrupts while the exchange-end record `done` is flushing, presses Ctrl+D before the completion arrives, and the completion arrives while shutdown waits for the input reader
- **THEN** nothing is submitted, `B` appears exactly once under `queued, not sent`, and no draft text is printed

### Requirement: Queued input and steering
While a turn runs, Enter SHALL add the draft to a visible queue above the composer. When the client learns, from an update or a snapshot, that the watched exchange's request is `completed` with `outcome.state: done` and the user did not interrupt it, it SHALL submit the whole queue as one prompt, joined by blank lines. When the exchange ends otherwise, the queue SHALL move back to the front of the draft, unless shutdown has started (Shutdown stops new sends), and nothing is sent.

#### Scenario: Queue sent after the turn
- **WHEN** the user queues `also run analyze` during a turn whose submit request then completes with outcome `done`
- **THEN** one `submit` with text `also run analyze` is sent after the update completing the exchange's request

#### Scenario: End found in a snapshot
- **WHEN** the update completing the exchange's request is dropped, and the snapshot after the resync shows it completed `done`
- **THEN** the queue is submitted once

#### Scenario: End seen twice
- **WHEN** the client receives the completing update and then a snapshot that also shows the exchange ended
- **THEN** only one `submit` is sent

#### Scenario: Queue after an interrupt
- **WHEN** the user interrupts a turn while the queue holds two messages and the request outcome has not arrived
- **THEN** nothing is submitted and both messages remain queued
- **WHEN** the watched submit request completes with outcome `cancelled`
- **THEN** nothing is submitted, the queue is empty, and the draft holds both messages joined by a blank line

### Requirement: Enter queues until the submit settles
From sending a `submit` until its refusal or settlement, ordinary Enter SHALL queue the draft, including after an admission reply but before the mirror shows the exchange running. The existing command, draft-limit and shutdown rules still apply. Enter SHALL NOT send another `submit` during that interval.

#### Scenario: Enter after admission before the exchange update
- **WHEN** the user submits `fix the test`, the reply admits exchange K, the user types `then lint` and presses Enter before K appears in the mirror, and K subsequently appears and its submit request completes with outcome `done`
- **THEN** Enter queues `then lint` without sending a command, and exactly one `submit` containing `then lint` is sent after the original request completes

#### Scenario: Settled by a snapshot before the exchange shows
- **WHEN** the user submits `fix the test`, the reply admits exchange K, the user queues `then lint` with Enter before K appears, and a replacement snapshot shows the submit request completed with outcome `done` without the mirror ever showing K running
- **THEN** Enter sent nothing, and exactly one `submit` containing `then lint` is sent once the snapshot is applied

#### Scenario: Snapshot after admission shows only the exchange end
- **WHEN** the reply admits exchange K, the user queues `then lint`, and a replacement snapshot shows K ended `done` but the submit request still `admitted`
- **THEN** nothing is submitted and the queue remains visible
- **WHEN** the request completion subsequently arrives with outcome `done`
- **THEN** exactly one `submit` containing `then lint` is sent

### Requirement: Watched exchange identity
The client SHALL watch an exchange only when its node's `request` field holds the pending submit's id, and SHALL take the end from that request's outcome, handling it once per submit request id however the client learns of it.

#### Scenario: Exchange key reused after a rewind
- **WHEN** `r1` ran as `x-00000012` and ended `done`, the session was rewound to turn 11, `r2` starts a new `x-00000012`, the user queues `then lint`, a resync arrives, and `r2` completes with outcome `done`
- **THEN** `then lint` is submitted once, after `r2` ends, and `r1`'s old completion never triggers a submit

### Requirement: Sends checked against the line limit
Before submitting the queue at a `done` end, and before Alt+M sends, the client SHALL encode the command and check the 1 MiB line limit, escaping included; an Alt+M that joins a `dispatch pending` queue sends nothing then and is checked at dispatch. A queue that does not fit SHALL move to the front of the draft with the notice `too large to send in one message (limit 1 MiB)`; an Alt+M that does not fit SHALL send nothing and move nothing.

#### Scenario: Queue too large to send
- **WHEN** the queue holds three messages of 400 KiB each and the watched submit request completes with outcome `done`
- **THEN** no `submit` is sent, the three messages move to the front of the draft joined by blank lines, and the dock shows `too large to send in one message (limit 1 MiB)`

#### Scenario: Escaping makes the queue too large
- **WHEN** the queue holds 600 KiB of text made of control characters, under 1 MiB raw but over it once JSON-escaped, and the watched submit request completes with outcome `done`
- **THEN** no `submit` is sent, the queue moves to the draft, and the dock shows the size notice

#### Scenario: Alt+M too large
- **WHEN** the queue and draft together encode over 1 MiB and the user presses Alt+M
- **THEN** nothing is sent, the queue and draft stay as they were, and the dock shows the size notice

### Requirement: Commands never steer
Alt+M during a turn on a command entry, in the draft or as the only queued entry with an empty draft, SHALL be refused with `a command cannot steer; use //`, sending nothing and leaving the draft and the queue unchanged.

#### Scenario: Queued command cannot steer
- **WHEN** a turn runs, the queue holds only `/review lib/a.dart`, the draft is empty, and the user presses Alt+M, then the turn ends `done`
- **THEN** no `steer` is sent at Alt+M, the queue is unchanged, the dock shows `a command cannot steer; use //`, and one `submit` with `/review lib/a.dart` is sent after the turn ends

#### Scenario: Command cannot steer
- **WHEN** a turn runs and the user presses Alt+M on `/review lib/a.dart`
- **THEN** nothing is sent, the draft stays, and the dock shows `a command cannot steer; use //`

### Requirement: Commands sent alone
A draft starting with one `/` and a name that is not a client command SHALL be an engine command entry, never joined with other text: Enter or Alt+M that would join it SHALL be refused with `a command is sent alone; wait for the turn to end`. An entry after the first starting with `//` SHALL lose one slash when joined, and so SHALL every such entry of a `steer`.

#### Scenario: Client command with Alt+M
- **WHEN** a turn runs and the user presses Alt+M on `/effort`
- **THEN** the effort picker opens, no `steer` is sent, and the queue is unchanged

#### Scenario: Client command with a queue
- **WHEN** the queue holds `also run analyze` during a turn and the user presses Enter on `/effort`
- **THEN** the effort picker opens, no refusal is shown, and the queue still holds `also run analyze`

#### Scenario: Alt+Up onto a nonempty draft
- **WHEN** the queue holds `a` and `b`, the draft holds `c`, and the user presses Alt+Up
- **THEN** the draft is `b`, a blank line and `c`, and the queue holds `a`

#### Scenario: Alt+Up with a queued command
- **WHEN** the queue holds `/review lib/a.dart`, the draft holds `Do not modify files.`, and the user presses Alt+Up
- **THEN** nothing moves, and the dock shows `a command is kept alone; clear the draft first`

#### Scenario: Alt+Up onto a command draft
- **WHEN** the queue holds `fix it`, the draft holds `/review lib/a.dart`, and the user presses Alt+Up
- **THEN** nothing moves, and the same notice is shown

#### Scenario: Alt+Up onto an escaped slash draft
- **WHEN** a turn runs, the queue holds `fix it`, the draft holds `//tmp is full`, the user presses Alt+Up, the turn then ends with an empty queue, and the user presses Enter
- **THEN** the draft becomes `fix it`, a blank line and `/tmp is full` (the escape slash is dropped once the text no longer starts the draft, freeing its byte), and the exchange prompt is exactly that text

#### Scenario: Text after a queued command
- **WHEN** the queue holds `/review lib/a.dart` and the user presses Enter on `Do not modify files.`
- **THEN** the Enter is refused with `a command is sent alone; wait for the turn to end`, and the text stays in the draft

#### Scenario: Command after queued text
- **WHEN** the queue holds `fix the test` and the user presses Enter on `/review lib/a.dart`
- **THEN** the Enter is refused with the same notice, and at `done` the queue sends `fix the test` alone

#### Scenario: Command alone in the queue
- **WHEN** the queue holds only `/review lib/a.dart` and the turn ends `done`
- **THEN** one `submit` with `/review lib/a.dart` is sent, and the engine expands the command

#### Scenario: Escaped literal slash later
- **WHEN** the queue holds `fix it` then `//tmp is full`
- **THEN** the `submit` text is `fix it`, a blank line and `/tmp is full`

### Requirement: Returned steer text stays literal
When steer text starting with `/` returns to the draft, after a refusal, a drop or an Alt+U restore, and ends up at the start of the draft, the client SHALL add one `/` in front of it, the added byte counting against the 4 MiB budget; placed behind other text it SHALL get none.

#### Scenario: Refused steer that reads like a command
- **WHEN** the user steers with `//review lib/a.dart`, the engine receives `/review lib/a.dart` as text, the steer is refused `idle`, and the user presses Enter
- **THEN** the draft held `//review lib/a.dart`, and the `submit` reaches the model as the text `/review lib/a.dart` with no command expanded

#### Scenario: Return at the exact budget limit
- **WHEN** a steer `//review` (sent as `/review`, its restoring byte reserved) is pending, the draft holds `notes` plus text bringing the total charge, reserved byte and separator included, to exactly 4,194,304 bytes, no cleared draft is held, and the steer is then refused
- **THEN** the draft is `//review`, a blank line and the earlier draft, and the charge is exactly 4,194,304 bytes

#### Scenario: Enter on a command that fills the budget
- **WHEN** a turn runs, the draft `/review lib/a.dart` brings the total exactly to 4 MiB, no cleared draft is held, and the user presses Enter
- **THEN** nothing moves, the draft keeps the command, and the dock shows `draft limit is 4 MiB`

#### Scenario: Literal steer at the exact limit
- **WHEN** a turn runs, the draft `//review` brings the total exactly to 4 MiB, and the user presses Alt+M
- **THEN** the `steer` `/review` is sent, since the removed slash funds the reserved byte; if it is refused, the draft holds `//review` and the total is exactly 4 MiB

#### Scenario: Interrupt at the exact limit with a queued command
- **WHEN** the queue holds `/review lib/a.dart` (its reserved byte counted), the draft holds `notes` plus text bringing the total charge, separator included, to exactly 4,194,304 bytes, no cleared draft is held, the user interrupts, and the watched submit request subsequently completes with outcome `cancelled`
- **THEN** the draft is `//review lib/a.dart`, a blank line and the earlier draft, and the charge is exactly 4,194,304 bytes

#### Scenario: Deferred refusal at the exact limit
- **WHEN** the queue holding only `/review lib/a.dart` (its reserved byte counted) is `dispatch pending`, the draft holds `notes` and text filling the rest of the budget, separator included, and the `select` is refused
- **THEN** the draft starts with `//review lib/a.dart`, then a blank line and the earlier draft, and the total stays within 4 MiB

#### Scenario: Deferred refusal into an empty draft at the limit
- **WHEN** the queue holding only `/review lib/a.dart` is `dispatch pending`, the draft is empty, the cleared-draft slot holds the rest of the budget, and the `select` is refused
- **THEN** the draft is `/review lib/a.dart` with one leading slash, still a command, and the total stays within 4 MiB

#### Scenario: Admitted steer dropped at the exact limit
- **WHEN** steer `//review` (sent as `/review`) is admitted, the draft then holds `notes` plus text bringing the total charge, the still-reserved byte and separator included, to exactly 4,194,304 bytes, no cleared draft is held, and the steer is dropped
- **THEN** the draft is `//review`, a blank line and the earlier draft, and the charge is exactly 4,194,304 bytes, because admission did not release the byte

#### Scenario: Restored ahead of a command draft
- **WHEN** the draft holds `/review lib/b.dart` and the user restores dropped steer `/tmp is full` with Alt+U
- **THEN** the draft starts with `//tmp is full`, then a blank line and `/review lib/b.dart`, so pressing Enter submits text and no command

### Requirement: Returned commands never take arguments
When an automatic return to the draft would put a command entry in front of other text, the client SHALL double the entry's leading `/` and show `command kept as text: remove one / to run it alone`. A command entry returned into an empty draft SHALL stay a command.

#### Scenario: Interrupted queue with a command
- **WHEN** the queue holds `/review lib/a.dart`, the draft holds `Do not modify files.`, the user interrupts, and the watched submit request subsequently completes with outcome `cancelled`
- **THEN** the draft is `//review lib/a.dart`, a blank line and `Do not modify files.`, the notice is shown, and Enter pressed after that completion sends it as text with no command expanded

#### Scenario: Refused command submit with a queue
- **WHEN** `/review lib/a.dart` is submitted, `fix the test` is queued while it awaits admission, and the `submit` is refused
- **THEN** the draft starts with `//review lib/a.dart` followed by `fix the test`, and the notice is shown

#### Scenario: Refused deferred dispatch of a command
- **WHEN** the queue holding only `/review lib/a.dart` is `dispatch pending`, the user types `also check b` without Enter, and the `select` is refused
- **THEN** the draft starts with `//review lib/a.dart` followed by `also check b`, and the notice is shown

#### Scenario: Command returned into an empty draft
- **WHEN** the queue holding only `/review lib/a.dart` returns after an interrupt, once the request's outcome is applied, and the draft is empty
- **THEN** the draft is `/review lib/a.dart`, and Enter runs the command

### Requirement: Steering from the composer
Alt+M SHALL check, in order: command isolation, awaiting admission (no send, `steering opens when the turn starts`), a `dispatch pending` queue (append the draft), an idle outstanding `select` (act as Enter), the pending limits (wait). Only then SHALL it move the queue and draft, joined by blank lines, into one pending send, leaving both empty, as one `steer`, or one `submit` when idle. A refused or dropped payload SHALL return whole. Text queued with Enter after Alt+M is a new queue.

#### Scenario: Alt+M while a queue waits is not a transfer
- **WHEN** a queue is `dispatch pending` or the engine is idle with a `select` outstanding, and the user presses Alt+M
- **THEN** nothing is sent at the key press; the rules of Pending queue owns the next submit and Selection drawn before it is used apply

#### Scenario: Alt+M while awaiting admission
- **WHEN** a `submit` is awaiting admission, the queue holds `a`, and the user presses Alt+M on `b`
- **THEN** nothing is sent, `a` stays queued, `b` stays in the draft, and the dock shows `steering opens when the turn starts`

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
Only text queued with Enter, or appended with Alt+M to a `dispatch pending` queue, SHALL be sent without a key press. A refused `submit` or `steer` and a dropped steer SHALL go to the front of the draft. A queue whose exchange ended other than `done` SHALL too, unless shutdown has started; the draft never sends itself. Returned texts SHALL keep send order, oldest first, until the user edits the draft; a later return SHALL then go first, keeping the edit but for a leading `//` losing one slash.

#### Scenario: Steer refused just before a done end
- **WHEN** the queue holds `a` and the draft `b`, the user presses Alt+M, then queues `c` with Enter, the steer is refused `idle`, and then the watched submit request's completion with outcome `done` arrives
- **THEN** one `submit` with `c` is sent, and the draft holds `a`, a blank line and `b`, which are not sent

#### Scenario: Done end before the steer's refusal
- **WHEN** the queue holds `a` and the draft `b`, the user presses Alt+M, then queues `c`, the watched submit request completes with outcome `done`, and then the steer's refusal `idle` arrives
- **THEN** one `submit` with `c` is sent at the end, and after the refusal the draft holds `a`, a blank line and `b`

#### Scenario: Refusal and end found in a snapshot
- **WHEN** after Alt+M on queue `a` and draft `b` and then queuing `c`, the steer's refusal arrives and the watched submit request's completion with outcome `done` is learned only from a snapshot after a resync
- **THEN** one `submit` with `c` is sent, and the draft holds `a`, a blank line and `b`

#### Scenario: Refusal after the end
- **WHEN** the watched submit request's completion with outcome `done` arrives, the queue is submitted, and then a steer's refusal `idle` arrives
- **THEN** the steer's text goes to the draft, and no second `submit` is sent

#### Scenario: Drop found in a snapshot
- **WHEN** a steer's drop update is lost and the snapshot after the resync shows it `failed` with `dropped: cancelled`
- **THEN** its text goes to the front of the draft once, and the queue is unchanged

#### Scenario: Steer refused because the queue is full
- **WHEN** a steer is refused with `too many queued steers` and the exchange later ends `done`
- **THEN** the steer's text stays in the draft, and only the queue is submitted

#### Scenario: Drops in send order
- **WHEN** steers `first` then `second` were admitted, the draft is empty, and the drop for `first` arrives, then the drop for `second`, with no key pressed between
- **THEN** the draft is `first`, a blank line and `second`, and both ids are carried with it

#### Scenario: Return after editing an earlier return
- **WHEN** steers `first` then `second` were admitted, the drop for `first` puts it in the draft, the user replaces it with `revised instruction`, and the drop for `second` arrives
- **THEN** the draft is `second`, a blank line and `revised instruction`, the edit is kept, and both ids are still carried with the draft

#### Scenario: Escaped steer dropped after an earlier one
- **WHEN** steers `first` then `//review` (sent as `/review`) were admitted, the draft is empty, and the drop for `first` arrives, then the drop for `//review`, with no key pressed between
- **THEN** the draft is `first`, a blank line and `/review`, no slash byte stays reserved, both ids are carried, and submitting it gives the model the same literal text

#### Scenario: Escaped steer dropped before an earlier one
- **WHEN** the same two steers are dropped, the drop for `//review` arriving first
- **THEN** the draft is first `//review`, then `first`, a blank line and `/review`, identical to the other order, with the freed byte released and both ids carried, and submitting it gives the model `first`, a blank line and the literal `/review`

#### Scenario: Edited escape behind a later return
- **WHEN** the drop for steer `first` puts it in the draft, the user replaces it with `//quit`, the drop for steer `second` arrives, and the user presses Enter
- **THEN** the draft before Enter is `second`, a blank line and `/quit`, the `submit` gives the model `second`, a blank line and the literal `/quit`, nothing exits, and both ids were carried and are acknowledged on admission

### Requirement: Undelivered steers from earlier runs
At start and after every resync, the client SHALL list the snapshot's dropped steers that are not dismissed, not its own pending sends, and not returned ids it still holds (Returned steers not listed twice), and show `N undelivered steers (Alt+U)` in the status line while there are any. Nothing SHALL be sent as input by itself.

#### Scenario: Steer dropped by a restart
- **WHEN** the client starts on a session whose snapshot holds steer `s5`, `failed` with `dropped: interrupted` and not dismissed
- **THEN** the status line shows `1 undelivered steers (Alt+U)`, the draft is empty, and nothing is sent

### Requirement: Client commands consume returned steers
A client command that runs on a draft carrying returned steer ids, by Enter or Alt+M, pickers and `/quit` included, SHALL count as clearing that draft and send `dismiss` for those ids while command input is open; a refused client command SHALL leave the draft and its ids unchanged.

#### Scenario: Returned steer edited into a client command
- **WHEN** dropped steer `s3` is returned to the draft, the user edits it into `/help` without emptying it and presses Enter, closes help, then types and submits `unrelated`, which is admitted
- **THEN** help opens, one `dismiss` for `s3` is sent when help opens, and the `unrelated` submit carries no steer id

#### Scenario: Picker opened with Alt+M on a returned steer
- **WHEN** dropped steer `s3` is returned and edited into `/effort`, and the user presses Alt+M
- **THEN** the effort picker opens, the draft is consumed, and one `dismiss` for `s3` is sent

#### Scenario: Refused concealed command keeps the ids
- **WHEN** dropped steer `s3` returns `run tests` into the draft, the user moves the cursor to its start and pastes 12 lines whose first is `/quit`, so the paste collapses and the leading command comes from the chip, and presses Enter before the notice is drawn
- **THEN** the client stays open, the draft keeps the chip and `run tests`, carries `s3`, and no `dismiss` is sent

### Requirement: Dismissal follows user action
The client SHALL carry an in-run dropped steer's id with the draft it was returned into, through edits, queueing and returns, and SHALL send `dismiss` only when a `submit` or `steer` carrying it is admitted, the draft is cleared with Ctrl+C or edited to empty, or a client command consumes it. A steer restored or dismissed from the Alt+U list, or one for which this client sent `dismiss`, SHALL stay out of the list and count for the rest of the run, even when a later snapshot shows it undismissed.

#### Scenario: Client dies before the user acts
- **WHEN** a steer is dropped and returned to the draft, and the client dies before the user sends or clears it
- **THEN** no `dismiss` was sent, and the next start lists it under `1 undelivered steers (Alt+U)`

#### Scenario: Stale snapshot after a restore
- **WHEN** the user restores `s5` with Alt+U, the `dismiss` reply is held, a resync snapshot taken before the dismissal still shows `s5` undismissed, and the dismissal then succeeds
- **THEN** `s5` is never listed again, its text is in the draft once, and the status line shows no undelivered count for it

#### Scenario: Dismissal never recorded
- **WHEN** the user restores `s5` and the engine exits before the `dismiss` is recorded
- **THEN** `s5` stays out of the list for this run, and a later client start lists it again

#### Scenario: Stale snapshot after a clear
- **WHEN** returned steer `s3` is cleared with Ctrl+C, its `dismiss` reply is held, and a resync snapshot taken before the dismissal shows `s3` undismissed
- **THEN** `s3` is not listed under Alt+U

#### Scenario: Stale snapshot after resubmission
- **WHEN** a `submit` holding `s3`'s returned text is admitted, the client sends `dismiss`, and a stale snapshot shows `s3` undismissed
- **THEN** `s3` is not listed under Alt+U

#### Scenario: Resubmitted but dismissal failed
- **WHEN** a `submit` holding `s3`'s returned text is admitted and recorded as an exchange, the `dismiss` is refused, and the client restarts
- **THEN** the exchange is intact, `s3` is listed under Alt+U because no dismissal was recorded, and nothing is sent until the user acts

#### Scenario: Dismissal refused
- **WHEN** the `dismiss` for `s3` is refused after a clear
- **THEN** `s3` stays out of the list for this run, and a later start lists it

#### Scenario: Edited returned steer sent
- **WHEN** steer `s3` with `run all tests` is returned to the draft, the user edits it to `run unit tests`, the `submit` is admitted, and the `dismiss` is recorded
- **THEN** the client sent `dismiss` for `s3`, and a later start does not list it

#### Scenario: Admission read after command input closed
- **WHEN** the edited `submit` carrying `s3` is pending, the user quits, shutdown closes the engine's command input, and the admission reply is then read
- **THEN** no `dismiss` is sent, the `submit` is shown as admitted, and the next start lists `s3` under Alt+U

#### Scenario: Edited returned steer refused
- **WHEN** the edited `submit` carrying `s3` is refused
- **THEN** the text returns to the draft still carrying `s3`, no `dismiss` is sent, and if the client dies then, the next start lists `s3`

#### Scenario: Unrelated text after a clear
- **WHEN** the user clears the draft carrying `s3` with Ctrl+C, then types and sends `other work`
- **THEN** `dismiss` was sent for `s3` at the clear, and the new `submit` carries no returned id

#### Scenario: Restored text sent
- **WHEN** the returned text is part of a `submit` that is admitted
- **THEN** the client sends `dismiss` for the dropped steer

### Requirement: One dismissal in flight
The client SHALL keep at most one `dismiss` in flight. Further dismissals SHALL wait as steer ids in the acted-on set, with no encoded command or correlation entry, and SHALL be sent one at a time after the previous reply or refusal, never delaying interactive commands. On connection loss or when command input closes, waiting ids SHALL be dropped unsent. A refused dismissal SHALL stay acted on for the run, with no automatic retry.

#### Scenario: Held dismissal and 100 more from Alt+U
- **WHEN** the reply to a first `dismiss` is held, the user dismisses 100 more entries from the Alt+U list and closes the overlay, so the ordinary composer owns input while a turn runs, types ordinary steer text, presses Alt+M and then Esc, all while that reply is still held
- **THEN** the `steer` and then the `interrupt` are sent without waiting for that dismissal, exactly one `dismiss` is outstanding throughout the held interval, all 101 entries left the list, and after the held reply the rest are sent one at a time, each after the previous reply

#### Scenario: Cleared draft carrying several returned ids
- **WHEN** steers `s1`, `s2` and `s3` returned into the draft and the user clears it with Ctrl+C
- **THEN** one `dismiss` is sent for `s1`, and `s2` then `s3` are sent each after the previous reply, with never more than one outstanding

#### Scenario: Command input closes before waiting dismissals are sent
- **WHEN** a `dismiss` for `s1` is outstanding with `s2` and `s3` waiting, the user quits, and command input closes before the reply for `s1` arrives
- **THEN** `s2` and `s3` are never sent, and the next start lists both, and `s1` too if its dismissal was not recorded

#### Scenario: Dismissal reply while the input reader stops
- **WHEN** a `dismiss` for `s1` is outstanding with `s2` and `s3` waiting, the user quits, the successful reply for `s1` arrives while the input reader stops, `dismiss` for `s2` is sent and recorded before command input closes, and `s3` is still waiting at closure
- **THEN** `s3` is never sent, and the next start lists only `s3`

### Requirement: Acknowledgement recorded before it is sent
Wherever another requirement says the client sends `dismiss`, the client SHALL record the dismissal intent and exclude the id from the Alt+U list and count at once, and transmit the command under One dismissal in flight. Intent dropped unsent when command input closes or the connection is lost SHALL NOT be treated as a durable dismissal.

#### Scenario: Stale snapshot while a cleared steer waits for dismissal
- **WHEN** another dismissal is outstanding, the user clears a draft carrying returned steer `s3`, and a resync snapshot shows `s3` undismissed before its command can be sent
- **THEN** `s3` remains absent from Alt+U and its count, no second dismissal is outstanding, and the client sends `dismiss` for `s3` after the first reply while command input remains open

### Requirement: Returned steers not listed twice
While this client holds a returned, unacknowledged steer ID, whether attached to the draft, a queued entry or a pending send, it SHALL exclude that ID from the Alt+U list and status-line count, including after resync.

#### Scenario: Resync after the return
- **WHEN** steer `s3` is dropped and returned to the draft, and a resync follows
- **THEN** `s3` is not listed under Alt+U and the status line shows no undelivered count for it

#### Scenario: Draft cleared
- **WHEN** the user clears the draft holding `s3`'s text with Ctrl+C
- **THEN** the client sends `dismiss` for `s3` and keeps the id as acted on, out of the Alt+U list, until an update or snapshot shows it dismissed

#### Scenario: Resync after queueing a returned steer
- **WHEN** dropped steer `s3` returns to the draft, the user queues that draft with Enter during another exchange, and a resync snapshot shows `s3` undismissed
- **THEN** the queue still holds the text once, `s3` is absent from Alt+U and its count, and no `dismiss` has been sent

#### Scenario: Resync while a returned steer's resubmission awaits admission
- **WHEN** dropped steer `s3` returns to the draft, the user submits it, a resync snapshot shows `s3` undismissed before the reply, and the reply then refuses the `submit`
- **THEN** `s3` is absent from Alt+U and its count throughout, the refused text returns to the draft still carrying `s3`, and no `dismiss` has been sent

### Requirement: Restoring an undelivered steer
Alt+U SHALL open an overlay listing the undelivered steers, oldest first. Enter SHALL move a steer's text to the front of the draft and send `dismiss`, `d` SHALL send `dismiss` alone, and `y` SHALL copy the text. A text that would take the draft past 4 MiB SHALL NOT be moved, and the overlay shows `draft full: copy it with y`.

#### Scenario: Restore a steer
- **WHEN** the user opens the list with Alt+U and presses Enter on `s5`
- **THEN** `s5`'s text is at the front of the draft, `dismiss` is sent for `s5`, and the status segment is gone

#### Scenario: Recovered text larger than the draft budget
- **WHEN** the session holds nine undelivered steers of 500 KiB each, dropped in nine exchanges by another client
- **THEN** the client starts with an empty draft and lists all nine; restoring them one by one moves the first eight (4,096,014 bytes: eight texts of 512,000 bytes and seven two-byte separators, under 4,194,304), and the ninth stays listed and shows `draft full: copy it with y`

### Requirement: Sent text kept until settled
The client SHALL keep each sent text by request id until its outcome is known, and SHALL never resend a text by itself.

#### Scenario: Steer outcome unknown
- **WHEN** a `steer` is sent and no reply or outcome has arrived
- **THEN** its text is held under its request id and is not sent again

### Requirement: Pending text budget
The draft, the queue and all pending or undelivered text sent in this client run, with their separators, SHALL fit in 4 MiB together, and input that would exceed it is refused with a notice. At most 16 steers and one `submit` SHALL be pending at once.

#### Scenario: Draft full with a steer pending
- **WHEN** a 900 KiB steer is pending and the draft and queue hold 3,180 KiB
- **THEN** a further 100 KiB paste is refused with a notice, so the steer's text can return without passing 4 MiB

### Requirement: Pending sends
Only the command's reply settles whether it was admitted; a pending send absent from a snapshot SHALL stay pending.

#### Scenario: Snapshot before the reply
- **WHEN** a `steer` is sent, a snapshot that does not list it arrives, then the reply `admitted`, and then the record creating step `s-00000014` lists it
- **THEN** the steer stays pending through the snapshot, its text is not returned to the draft, its row reads `steering` until that record arrives, and the transcript shows it once, at `s-00000014`

#### Scenario: Snapshot after admission
- **WHEN** the snapshot already shows the steer admitted and its reply arrives after it
- **THEN** the steer is tracked once as admitted

### Requirement: Settled without the exchange node
An admitted `submit` SHALL be settled by its own outcome in `meta/requests` even when the client never saw its exchange node and no snapshot holds it.

#### Scenario: Exchange never seen
- **WHEN** the reply admits `r5`, the update creating its exchange is dropped, the exchange then loses ownership and is removed, and a snapshot shows `r5` completed `cancelled` with no exchange node
- **THEN** the queue returns to the draft, and the next Enter submits

### Requirement: Alt+M before the turn starts
While a `submit` awaits admission, or its reply admitted exchange K before the mirror shows K running, Alt+M SHALL move no payload and SHALL show `steering opens when the turn starts`, after client commands and concealed-command checks are resolved as usual.

#### Scenario: Alt+M before the reply
- **WHEN** the user submits `fix the test`, queues `then lint`, types `use the fake clock` and presses Alt+M before the `submit` reply
- **THEN** no `steer` is sent, the queue and draft are unchanged, and the notice shows

#### Scenario: Reply before the exchange update
- **WHEN** the reply admits `x-00000015` and the update creating it has not arrived, and the user presses Alt+M
- **THEN** the notice shows, and after that update arrives Alt+M sends one `steer` for `x-00000015`

#### Scenario: Client command on Alt+M while awaiting admission
- **WHEN** a `submit` awaits admission, the draft is `/help` carrying returned steer id `s3`, and the user presses Alt+M
- **THEN** help opens, the draft is consumed, exactly one `dismiss` for `s3` is sent, the `submit` still awaits admission, and no new `submit` or `steer` is sent

#### Scenario: Client command on Alt+M before the exchange shows
- **WHEN** a `submit`'s admission reply has arrived but the mirror does not yet show its exchange, the draft is `/help` carrying returned steer id `s4`, and the user presses Alt+M
- **THEN** help opens, the draft is consumed, exactly one `dismiss` for `s4` is sent, the `submit` stays admitted and not yet shown, and no new `submit` or `steer` is sent

### Requirement: Awaiting admission
A sent `submit` SHALL be awaiting admission until its reply. An exchange-end record alone SHALL NOT settle a submit. If the mirror shows the request's durable outcome before the reply, the client SHALL record it and apply it once after admission is confirmed; if only the exchange has ended, it SHALL keep waiting for the request outcome. A refused `submit` SHALL return its text to the front of the draft, followed by the queue unless shutdown has started (Shutdown stops new sends).

#### Scenario: Exchange done before the reply
- **WHEN** the user submits `fix the test`, queues `then run it`, and a snapshot shows that request completed with outcome `done` before the `submit` reply arrives
- **THEN** nothing is sent until the reply `admitted` arrives, and then the queue `then run it` is submitted once

#### Scenario: Refused first submit with a queue
- **WHEN** the user submits `fix the test`, queues `then run it`, and the reply refuses the `submit`
- **THEN** the draft starts with `fix the test`, then a blank line and `then run it`, the queue is empty, and nothing is sent

#### Scenario: Exchange ended before admission reply, request still admitted
- **WHEN** the user submits `fix the test`, queues `then run it`, a snapshot shows the exchange ended `done` but its request still `admitted`, and the admission reply arrives while the request-completion flush is held
- **THEN** nothing is submitted, the queue remains visible, and after the flush succeeds and the request completion arrives, exactly one submit containing `then run it` is sent

### Requirement: Concealed command confirmed after the notice
An Enter SHALL confirm a concealed command only if it was acquired after a written frame finished drawing the notice for the current draft revision. An Enter acquired earlier, or with no usable frame record, SHALL be refused with the notice.

#### Scenario: Enters acquired before the notice
- **WHEN** a collapsed paste starts with `/quit`, the reader acquires two Enters before any frame draws the notice, the first is processed and a frame writes the notice, then the second is processed
- **THEN** the second Enter is refused with the notice and `/quit` does not run; a fresh Enter acquired after that frame runs it

### Requirement: Commands inside a collapsed paste
Command routing SHALL read the draft with chips expanded. When any part of the leading `/` and name comes from a collapsed chip, the chip SHALL show `starts /<name>` with the complete name, and Enter SHALL be refused, showing `paste starts /<name>: Enter again runs it`, until a written frame has drawn that notice for the current draft revision; then a later Enter SHALL proceed. Alt+M SHALL always be refused with the notice, in any state.

#### Scenario: Pasted workspace command
- **WHEN** the user pastes 12 lines starting with `/review` into an empty draft and presses Enter
- **THEN** nothing is sent, the chip reads `starts /review`, the notice is drawn, and the next Enter sends the `submit`, expanded by the engine as `review`'s arguments

#### Scenario: Pasted client command
- **WHEN** the user pastes 12 lines starting with `/quit` and presses Enter
- **THEN** the client does not quit; the notice names `/quit`, and only an Enter after it was drawn runs it

#### Scenario: Pasted command with a queue
- **WHEN** a turn runs with `A` queued and the user presses Enter on a chip starting with `/review`, and after the notice is drawn presses Enter again
- **THEN** the first press shows the confirmation notice and changes neither text; the second is refused with `a command is sent alone; wait for the turn to end`, because the expanded draft is a command entry and the queue holds `A`

#### Scenario: Queue sent between the two presses
- **WHEN** as above, the turn ends `done` after the first press and `A` is sent as the next turn, and the user then presses Enter again at the same draft revision
- **THEN** the queue is empty, so the confirmed `/review` entry is queued alone behind the running turn

#### Scenario: Resize between the presses
- **WHEN** after the notice for `/review` is drawn the terminal is resized to 60×12 and the user presses Enter again
- **THEN** the notice still fits on one row, the confirmation stands, and the command proceeds

#### Scenario: Pasted client command with Alt+M during a turn
- **WHEN** a turn runs, the user pastes 12 lines starting with `/quit` and presses Alt+M before the next frame is written
- **THEN** the client does not quit and sends no `steer`; the notice is drawn, and only a later Enter at the same draft revision runs `/quit`

#### Scenario: Pasted effort command with Alt+M during a turn
- **WHEN** a turn runs and the user presses Alt+M on a chip starting with `/effort`
- **THEN** the Alt+M shows the notice and opens nothing; once a frame has drawn it, the next Enter opens the effort picker

#### Scenario: Alt+M twice on a concealed command
- **WHEN** a turn runs, the user presses Alt+M on a chip starting with `/quit`, a frame draws the notice, the user presses Alt+M again, and then Enter
- **THEN** both Alt+M presses are refused with the notice and send nothing, and the Enter, the first after the drawn notice, runs `/quit`

#### Scenario: Typed slash before a chip
- **WHEN** the user types `/` and pastes 12 lines starting with `quit`, then presses Enter
- **THEN** the chip reads `starts /quit`, the client does not quit, and the notice is drawn first

#### Scenario: Name split across a chip
- **WHEN** the user types `/re` and pastes 12 lines starting with `view`, then presses Enter
- **THEN** the chip reads `starts /review` and nothing is sent until an Enter after the notice is drawn

#### Scenario: Split literal slashes
- **WHEN** the user types `/` and pastes 12 lines starting with `/review`
- **THEN** the expanded draft starts with `//review`, it is literal text, and Enter sends it at once

#### Scenario: Pasted literal slash text
- **WHEN** the user pastes 12 lines starting with `//review` and presses Enter
- **THEN** the chip reads `starts //review` and the text is sent at once as literal text

### Requirement: Long command names in a paste
A concealed command name whose confirmation notice, rendered through the safe text form, is wider than 60 columns SHALL never be confirmed: the chip SHALL show `starts with a long command`, and every Enter or Alt+M on that draft SHALL be refused with `long command name in paste; Alt+E expands it`, leaving the draft and queue unchanged.

#### Scenario: Long command name in a paste
- **WHEN** at 60×12 the user pastes 12 lines whose first starts with `/` and 2,100 characters without whitespace, and presses Enter twice
- **THEN** both presses are refused with `long command name in paste; Alt+E expands it`, the chip reads `starts with a long command`, nothing is sent, and the draft and queue are unchanged

#### Scenario: Double-width command name
- **WHEN** a paste starts with `/` and 24 double-width characters, so the notice would need 83 columns (35 fixed plus 48)
- **THEN** the name is not confirmable, and Enter is refused with the Alt+E notice

#### Scenario: Command name with control markers
- **WHEN** a paste's command name holds control characters whose safe-text markers take the notice past 60 columns
- **THEN** the name is not confirmable, and Enter is refused with the Alt+E notice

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

### Requirement: Selection drawn before it is used
While a `select` is outstanding, the client SHALL NOT send a `submit`, by Enter, by idle Alt+M (which acts as Enter) or by automatic queue dispatch, until the reply is applied and a frame has drawn the resulting status line. A waiting Enter SHALL send only if the draft is unchanged since it was pressed; any change cancels it, and the draft stays for another Enter.

#### Scenario: Enter right after a model change
- **WHEN** the user picks `gpt-6.1-sol` while idle and presses Enter before the `select` reply arrives
- **THEN** the submit is sent only after a frame shows `gpt-6.1-sol` in the status line

#### Scenario: Idle Alt+M waits on a selection
- **WHEN** the user picks a model while idle, presses Alt+M on `review the migration` before the reply, and the `select` is accepted
- **THEN** the `submit` is sent only after a frame shows the new model

#### Scenario: Idle Alt+M on a refused selection
- **WHEN** the user presses Alt+M on `review the migration` with a `select` outstanding, and it is refused
- **THEN** nothing is sent, and the text stays in the draft

#### Scenario: Edit after acceptance, before the frame, with Alt+M
- **WHEN** the user presses Alt+M with a `select` outstanding, the reply accepts it, and the user types a character before the frame
- **THEN** the waiting send is cancelled and nothing is sent

#### Scenario: Paste while Enter waits
- **WHEN** the user picks a model while idle, presses Enter on `fix it`, pastes more text before the reply, and the `select` is accepted
- **THEN** no `submit` is sent, and the draft holds `fix it` with the pasted text

#### Scenario: Clear while Enter waits on a refusal
- **WHEN** the user presses Enter on `fix it` with a `select` outstanding, clears the draft with Ctrl+C, and the `select` is refused
- **THEN** nothing is sent, and the draft is empty

#### Scenario: Change after the reply, before the frame
- **WHEN** the `select` reply accepting the model is applied, and the user types a character before a frame draws the new status line
- **THEN** the waiting Enter is cancelled and nothing is sent

#### Scenario: Effort change before the queue is sent
- **WHEN** the user changes effort to `high` while a turn runs with one message queued, and the turn's `done` outcome arrives before the `select` reply
- **THEN** the queue is sent only after a frame shows `high` without `(next turn)`

### Requirement: Pending queue owns the next submit
The client SHALL refuse another pick with `selection pending` until the outstanding selection's outcome is drawn and any waiting submit is sent or returned. While a queue is `dispatch pending`, Enter and Alt+M SHALL append the draft to it, except that an append joining a command entry with other text SHALL be refused as in Commands sent alone; the 1 MiB check SHALL run at dispatch. Alt+Up taking its last item SHALL cancel the dispatch.

#### Scenario: Second pick before the frame
- **WHEN** a queue holding `A` is `dispatch pending`, the reply accepting effort `high` is applied, and the user picks `low` before a frame draws `high`
- **THEN** the pick is refused with `selection pending`, a frame draws `high`, `A` is sent, and only then can `low` be picked

#### Scenario: Second pick before a refusal is drawn
- **WHEN** the `select` for `high` is refused, and the user picks `low` before a frame draws `selection refused`
- **THEN** the pick is refused with `selection pending`, and is allowed after that frame and after the queue went to the draft

#### Scenario: Done with an empty queue during a selection
- **WHEN** a turn runs with nothing queued, the user picks effort `high`, the turn ends `done` before the reply, the user types `A`, presses Alt+M and then adds `B` to the draft, and the selection is accepted and drawn
- **THEN** no queue was marked, the Alt+M became a waiting Enter bound to the draft `A`, the edit cancelled it, nothing is sent, `AB` stays in the draft, and no empty `submit` is ever sent

#### Scenario: Done with an empty queue, then acceptance
- **WHEN** as above but the user does not edit after Alt+M on `A`, and the selection is accepted and drawn
- **THEN** one `submit` with `A` is sent and the draft is empty

#### Scenario: Done with an empty queue, then refusal
- **WHEN** as above but the user does not edit after Alt+M on `A`, and the selection is refused
- **THEN** nothing is sent, the draft holds `A`, and the dock shows `selection refused`

#### Scenario: Alt+M while a queue waits on a selection
- **WHEN** a queue holding `A` is `dispatch pending`, the user presses Alt+M on `B`, and the selection is accepted and drawn
- **THEN** nothing is sent at the key press, and one `submit` with `A` then `B` is sent after the frame

#### Scenario: Alt+M while a queue waits, then a refusal
- **WHEN** the user presses Alt+M on `B` with `A` `dispatch pending`, and the `select` is refused
- **THEN** nothing is sent, and the draft starts with `A` and `B`

#### Scenario: Alt+M while a queue waits, payload too large
- **WHEN** `A` is 700 KiB and `dispatch pending`, the user presses Alt+M on a 400 KiB `B`, and the selection is accepted and drawn
- **THEN** no `submit` is sent, `A` and `B` move to the front of the draft, and the dock shows the size notice

### Requirement: Selection replies during shutdown
Once shutdown starts, a selection reply SHALL still update the selection state but SHALL neither dispatch the queue nor return it to the draft. The queue SHALL remain available for the exit printout as specified by Shutdown stops new sends.

#### Scenario: Selection refused after shutdown starts
- **WHEN** the queue holds `A`, an uninterrupted submit request completes with outcome `done` before the outstanding selection reply, the queue becomes `dispatch pending`, the draft holds `B`, shutdown starts, and the selection refusal arrives while the input reader stops
- **THEN** nothing is submitted, `A` appears exactly once under `queued, not sent`, and `draft, not sent` holds only `B`

### Requirement: Selection refused with a dispatch pending
The client SHALL send one `select` at a time. A `done` for an uninterrupted submit, applied while the selection is pending (reply unapplied or undrawn), SHALL mark a nonempty queue `dispatch pending`. If the reply was applied first, the queue SHALL be sent once its outcome is drawn; if `done` came first, an acceptance sends it after the frame and a refusal SHALL return it to the draft unsent. A refusal SHALL leave a waiting Enter's text in the draft.

#### Scenario: Refusal after done
- **WHEN** a turn runs with one message queued, the user changes effort, the turn ends `done`, and the `select` is then refused
- **THEN** nothing is submitted, the message is at the front of the draft, and the dock shows `selection refused; queue returned to the draft`

#### Scenario: Refusal then done in one batch
- **WHEN** a turn runs with one message queued, the user changes effort, and the refusal reply and the `done` update arrive in one batch, in that order, before any frame
- **THEN** the queue is marked `dispatch pending`; a frame draws `selection refused` with the old effort, and the queue is then sent once

#### Scenario: Refusal, done and Alt+M before the frame
- **WHEN** with `A` queued, the refusal and then `done` are applied, and the user presses Alt+M on `B` before a frame
- **THEN** nothing is sent at the key press; after the frame draws `selection refused`, one `submit` with `A` then `B` is sent

#### Scenario: Acceptance, done and Alt+M before the frame
- **WHEN** with `A` queued, the acceptance and then `done` are applied, and the user presses Alt+M on `B` before a frame
- **THEN** after the frame draws the new effort, one `submit` with `A` then `B` is sent, and no other `submit` is sent

#### Scenario: Last item pulled back while dispatch waits
- **WHEN** `A` is the only queued message, `done` marks it `dispatch pending`, the user presses Alt+Up, and the selection is accepted and drawn
- **THEN** nothing is sent, `A` is in the draft, and a later Enter sends it

#### Scenario: Last item pulled back, then a refusal
- **WHEN** the same, but the `select` is refused
- **THEN** nothing is sent, `A` stays in the draft once, and the dock shows `selection refused`

#### Scenario: Text after a pending queued command
- **WHEN** the queue holding `/review lib/a.dart` is `dispatch pending`, the user types `Do not modify files.` and presses Enter, then Alt+M, and the selection is accepted and drawn
- **THEN** both keys are refused with `a command is sent alone; wait for the turn to end`, the draft and the queue are unchanged, and one `submit` with only `/review lib/a.dart` is sent

#### Scenario: Command draft after a pending queue
- **WHEN** the queue holding `fix the tests` is `dispatch pending`, the draft is `/review lib/a.dart`, the user presses Enter, then Alt+M, and the selection is accepted and drawn
- **THEN** both keys are refused with `a command is sent alone; wait for the turn to end`, the draft stays `/review lib/a.dart`, and one `submit` with only `fix the tests` is sent

#### Scenario: One of two items pulled back
- **WHEN** `A` and `B` are `dispatch pending`, the user pulls `B` back with Alt+Up, and the selection is accepted and drawn
- **THEN** one `submit` with `A` is sent, and `B` stays in the draft

#### Scenario: Done then refusal in one batch
- **WHEN** the exchange's `done` update and the `selection refused` reply arrive in one batch, in that order, with `A` queued
- **THEN** the queue is marked `dispatch pending`, the refusal returns it to the draft unsent, and the dock shows `selection refused; queue returned to the draft`

#### Scenario: Refusal before done
- **WHEN** a turn runs with one message queued, the user changes effort, the `select` is refused, and the turn then ends `done`
- **THEN** a frame shows `selection refused` with the old effort before the queue is sent, and the queue is sent at `done`

#### Scenario: Enter while a queue waits on a selection
- **WHEN** message `A` is queued, the user changes effort, the turn ends `done` before the reply, and the user then types `B` and presses Enter
- **THEN** `B` joins the queue after `A`; when the selection is accepted and drawn, one `submit` with `A` and `B` joined by a blank line is sent

#### Scenario: Enter after acceptance, before the frame
- **WHEN** a queue holding `A` is `dispatch pending`, the reply accepting the selection is applied, and the user presses Enter on `B` before the frame
- **THEN** one `submit` with `A` then `B` is sent after the frame

#### Scenario: Refusal with an appended draft
- **WHEN** a queue holding `A` is `dispatch pending`, the user presses Enter on `B`, and the `select` is refused
- **THEN** nothing is sent, and the draft starts with `A` and `B` joined by a blank line

#### Scenario: Late interrupt with a selection outstanding
- **WHEN** a turn runs with one message queued, the user changes effort, interrupts while the end record flushes, the request is recorded `done`, and the `select` is then accepted
- **THEN** the queue is never marked `dispatch pending`, nothing is submitted, and the message is in the draft

#### Scenario: Enter waiting on a refused selection
- **WHEN** the user picks a model while idle, presses Enter on `fix it` before the reply, and the `select` is refused
- **THEN** no `submit` is sent, `fix it` stays in the draft, and the dock shows `selection refused`

#### Scenario: Second pick while one is outstanding
- **WHEN** a `select` is outstanding and the user picks another model
- **THEN** no second `select` is sent, and the dock shows `selection pending`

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
The status line SHALL show the model and effort, the context in use with its route-qualified capacity (marked `estimated` when it is estimated, and showing `unknown` for whichever of usage or capacity is unknown), the workspace path, the running job count and the session id. When it does not fit, segments SHALL drop in a fixed order: session id, then jobs, then the path shortened and then dropped, keeping model, effort and context to last.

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
On `/quit`, Ctrl+D on an empty draft, engine exit, a client error, `SIGTERM` or `SIGHUP` on Linux, or a console termination event on Windows (bounded as in *Windows console termination*), the client SHALL shut down in this order: stop reading input, stop drawing frames, leave the alternate screen and restore the keyboard, mouse and paste modes it changed (once, by one owner, on every path), close the engine as the line client does, then print the transcript.

#### Scenario: Exit with a prompt open
- **WHEN** on Linux a permission prompt is open, a child job runs, the client receives SIGTERM, and the engine exits and both output streams end within the 15-second grace period
- **THEN** the client sends no answer, restores the terminal modes before initiating engine input closure, sends no kill, and prints the transcript after both output streams end

#### Scenario: Engine exits soon after the grace-period kill
- **WHEN** the user runs `/quit`, the engine does not exit within the 15-second grace period, the kill is sent, and the engine exits 100 ms later with both output streams ending at its exit
- **THEN** the 2-second post-kill timeout does not fire, no `engine did not exit after kill` failure is reported, and the printout runs

#### Scenario: Engine input close remains pending
- **WHEN** shutdown initiates closing command input, the close future never completes, and the engine neither exits nor ends its output streams
- **THEN** the client sends the kill 15 seconds after initiating closure, ends step 4 two seconds later with `engine did not exit after kill`, prints the transcript and unsent text, and exits with code 1

#### Scenario: Terminated
- **WHEN** the client receives `SIGTERM` while the alternate screen is active
- **THEN** the same shutdown runs and the terminal modes are restored

#### Scenario: Crash in the client
- **WHEN** an uncaught error is thrown in the client while the alternate screen is active, terminal output is healthy and standard error is writable
- **THEN** the terminal modes are restored, the error is printed to standard error, and the exit code is 1

#### Scenario: Client crash during a stalled frame on a shared terminal
- **WHEN** an uncaught client error starts shutdown while a frame write remains outstanding, standard error shares the terminal, and the write does not complete within the five-second guard
- **THEN** native terminal restoration and engine closure still run, neither descriptor receives another byte after the guard expires, and the client exits with status 1

### Requirement: Windows console termination
On a Windows console close, logoff or shutdown event, the control handler SHALL hand off to the single shutdown owner, starting it or escalating the one running, and block until it finishes. It SHALL skip any remaining engine grace and post-kill wait, never repeat a completed step, and run in priority order: native console-mode restoration, closing the engine's input, then the printout, with the transcript moved last if no part has started. Output Windows cuts off is lost (C132).

#### Scenario: Termination cut short after restoration
- **WHEN** a console close event arrives while an exchange runs and the draft holds text, and an injected process terminator ends the client right after the engine's standard input is closed
- **THEN** the console modes were restored before the terminator ran, the engine sees input EOF, cancels its exchange and releases the session lock on its own, and the draft text is not printed

#### Scenario: Termination with time to finish
- **WHEN** a console close event arrives while idle with text in the draft and the injected terminator never fires
- **THEN** shutdown restores the console modes, closes the engine's input without waiting the engine grace, prints the resume command, then `draft, not sent`, then the transcript last, and the handler returns only after that

#### Scenario: Transcript write fails after the draft on termination
- **WHEN** a console close event arrives while idle with `fix the parser` in the draft, standard error is an independent pipe, the injected terminator never fires, the draft part is written in full and the first transcript write then fails
- **THEN** the fake output accepts the recovery write, standard output receives exactly `CAN`, `ESC \` and an SGR reset after the failure and no further bytes, standard error receives `terminal output failed` and then the whole transcript, the draft is not written again, and the client exits with status 1

#### Scenario: Console closes during an ordinary transcript write
- **WHEN** `/quit` has reached step 5 with `fix the parser` in the draft and standard error an independent pipe, a transcript write is outstanding when a Windows console close event arrives, the injected terminator never fires, and that write then fails
- **THEN** the printout keeps the ordinary order, so standard error receives `terminal output failed`, the whole transcript, the resume command and then `fix the parser` under `draft, not sent` exactly once, and the client exits with status 1

#### Scenario: Console closes during ordinary engine grace
- **WHEN** `/quit` has restored the terminal and initiated engine input closure, the engine remains alive, a Windows console close event arrives one second into the 15-second grace period, the draft holds `fix the parser`, output is healthy and the injected terminator never fires
- **THEN** the existing shutdown owner stops waiting for the engine grace without waiting for its deadline, does not repeat restoration or input closure, prints `fix the parser` exactly once under `draft, not sent`, and releases the control handler after the termination path finishes

#### Scenario: Windows handoff qualification
- **WHEN** on Windows CI the pseudoconsole hosting the client is closed while the client runs
- **THEN** the control handler reaches the shutdown owner, the engine releases the session lock, and the client process exits without leaving the engine running
#### Scenario: Console closes during the post-kill wait
- **WHEN** ordinary shutdown closed the engine's input, the 15-second grace expired and the kill was sent, no engine exit has been observed, standard error has not ended and holds `engine: warn`, a Windows console close event arrives 100 ms into the 2-second post-kill wait on the fake clock, the draft holds `fix the parser`, output is healthy and the injected terminator never fires
- **THEN** step 4 ends at once without advancing the clock to the original deadline, no second kill or input closure is sent, the step counts as failed with `engine did not exit after kill`, the diagnostics ring is printed once with `engine: warn` followed by `engine diagnostics may be incomplete`, `fix the parser` is printed once under `draft, not sent`, and the client exits with status 1

### Requirement: Recovery after a failed terminal write
Every failed terminal write on a destination that is not abandoned SHALL be treated as an unknown prefix; a timed-out write gets no recovery write. Before any other output the backend SHALL write `CAN`, `ESC \`, and its phase's baseline (while rendering: SGR, scroll margins, cursor, every mode the client set and a full repaint), and SHALL NOT write the interrupted sequence's own terminator. If that write fails, or another write fails before it succeeds, the output SHALL be given up.

#### Scenario: Incomplete CSI sequence
- **WHEN** a fake output accepts `ESC [ 2` of a clear-screen sequence and then fails, and accepts the next write
- **THEN** the next write begins with `CAN` and `ESC \`, never a CSI final byte, then the reset baseline and a full repaint, and no further write precedes it

#### Scenario: Failed batch with an unknown accepted prefix
- **WHEN** a frame batch holding a scroll-margin change, SGR changes and text fails at an unknown point, and the fake output accepts the next write
- **THEN** the next write is the recovery write, its baseline resets scroll margins and SGR and re-sets every mode the client set, and the repaint redraws every cell

#### Scenario: Recovery write fails
- **WHEN** a frame batch fails and the recovery write fails too
- **THEN** the output is given up, nothing further is written to it, and shutdown runs as for a given-up output

### Requirement: Recovery follows the terminal phase
The recovery baseline SHALL follow the client's phase. During restoration it SHALL establish the normal-screen state, after which restoration continues and fullscreen is never re-entered. After restoration a failed printout write on a destination that is not abandoned SHALL get only `CAN`, `ESC \` and an SGR reset, once, and printing to standard output stops.

#### Scenario: Partial alternate-screen exit recovered
- **WHEN** during restoration the write leaving the alternate screen fails at an unknown point and the fake output accepts the next write
- **THEN** the next write is `CAN`, `ESC \` and the normal-screen baseline with the alternate screen left and client modes off, no repaint follows, the remaining restore steps run, and the exit printout is written on the normal screen

#### Scenario: Recovery fails during restoration
- **WHEN** during restoration a restore write fails and the recovery write fails too
- **THEN** the output is given up, nothing more is written to it, native modes are still restored, and the client exits with a nonzero status

#### Scenario: Draft write fails after restoration
- **WHEN** after restoration the write of the `draft, not sent` text fails and the fake output accepts the next write
- **THEN** the next write to standard output is only `CAN`, `ESC \` and an SGR reset, no alternate screen, mode or repaint is written, nothing more is printed to standard output, and the exit code is 1

### Requirement: Exit printout after a failed write
Steps 5 and 6 SHALL write one ordered list of parts: transcript, resume command, request parts by id, then answer, queued and draft text (transcript last on a Windows console termination before any part starts). A failed part write after restoration SHALL end output to standard output. An independent, unabandoned standard error SHALL then receive `terminal output failed`, the interrupted part whole and every later part, never a completed one; otherwise the rest is lost. Exit status SHALL be 1.

#### Scenario: Printout fails at the draft with an independent standard error
- **WHEN** the diagnostics ring holds `engine: warn`, standard error is a pipe, after restoration the transcript and the resume command reach standard output, the write of `draft, not sent` holding `fix the parser` fails, and the best-effort reset fails too
- **THEN** standard error holds `engine: warn` once, written before the transcript, then `terminal output failed` and the whole `draft, not sent` part with `fix the parser`; `engine: warn`, the transcript and the resume command are not repeated; standard output receives nothing more; and the exit status is 1

#### Scenario: Printout fails at the draft with a shared standard error
- **WHEN** the diagnostics ring holds `engine: warn`, standard error is the same terminal, after restoration the write of `draft, not sent` holding `fix the parser` fails, and the fake output accepts the next write
- **THEN** standard output receives exactly `CAN`, `ESC \` and an SGR reset after the failure and nothing more; standard error received `engine: warn` exactly once, before the transcript, and receives no further bytes after the draft failure, so no diagnostic is repeated; the draft is lost; and the exit status is 1

#### Scenario: Printout fails before the request-specific parts
- **WHEN** standard error is a pipe, submit `r4` with text `add tests` was admitted but its exchange never appeared, steer `r6` with text `use the fake clock` was admitted with no outcome seen, and the write of the resume command fails after the transcript was written
- **THEN** standard error holds `terminal output failed`, the resume command, `admitted, not yet shown (request r4)` with `add tests`, then `steer admitted, outcome not seen (request r6)` with `use the fake clock`, in that order; the transcript is not repeated; and the exit status is 1

#### Scenario: Printout fails inside the second request-specific part
- **WHEN** standard error is a pipe, the same `r4` and `r6` are pending, the draft holds `fix the parser`, standard output takes the transcript, the resume command and the `r4` part, and the write of the `r6` part fails
- **THEN** standard error holds `terminal output failed`, the whole `r6` part with `use the fake clock` and the `draft, not sent` part with `fix the parser`; the `r4` part is not repeated; and the exit status is 1

### Requirement: Bounded shutdown writes
Every client-side shutdown write SHALL go through one serialized writer per destination and SHALL complete within 5 seconds on the injected clock, or its destination is abandoned: nothing later is queued to it and the stall counts as its failed write, with no recovery write. Other destinations SHALL continue, and the process SHALL exit nonzero without waiting for abandoned writes.

#### Scenario: Diagnostics pipe never drains
- **WHEN** standard error is a fake pipe that never completes a write, the diagnostics ring is full, the draft holds `fix the parser`, and standard output is healthy
- **THEN** after 5 seconds on the fake clock standard error is abandoned, standard output receives the transcript, the resume command and `draft, not sent` with `fix the parser`, and the exit status is 1

#### Scenario: Fallback pipe stalls after the notice
- **WHEN** a `draft, not sent` write to standard output fails after restoration, the fake standard-error pipe accepts `terminal output failed` and then never completes the next write
- **THEN** after 5 seconds on the fake clock standard error is abandoned, nothing is queued after the stalled write, and the client exits with status 1

#### Scenario: Restoration write stalls
- **WHEN** during restoration the fake terminal output accepts part of the write leaving the alternate screen and then never completes it, standard error is a healthy pipe, and the draft holds `fix the parser`
- **THEN** after 5 seconds on the fake clock standard output is abandoned and no reset or other write is submitted to it, native console or termios restoration still runs, standard error holds `terminal output failed` and the exit printout with `fix the parser`, and the exit status is 1

#### Scenario: Draft write stalls
- **WHEN** after restoration the transcript reaches standard output, the `draft, not sent` write with `fix the parser` never completes, and standard error is a healthy pipe
- **THEN** after 5 seconds on the fake clock standard output is abandoned and no reset is submitted to it, standard error holds `terminal output failed` and the whole `draft, not sent` part with `fix the parser`, and the exit status is 1

#### Scenario: Diagnostics stall, then standard output fails
- **WHEN** standard error is an independent pipe whose diagnostics write never completes, and after the 5-second deadline the `draft, not sent` write with `fix the parser` to standard output fails
- **THEN** no write is submitted to the abandoned standard error after the stalled one, the draft is lost, and the exit status is 1

### Requirement: Process exit skips abandoned outputs
When the fullscreen client returns from `runCli` after abandoning standard output or standard error, the executable entry point SHALL NOT flush or otherwise await that destination again; it SHALL flush only destinations not abandoned, then exit with the client's status. CLI paths that abandon nothing SHALL keep flushing both streams before exit as today.

#### Scenario: Stalled standard error at process exit
- **WHEN** the executable's finalization runs the fullscreen client with the diagnostics ring holding `engine: warn` and the draft holding `fix the parser`, a fake standard error that the D19 test positively classifies as an independent non-terminal pipe and whose write of that diagnostic stays pending forever, healthy standard output, and the 5-second shutdown deadline expired on the fake clock
- **THEN** the transcript and `draft, not sent` holding `fix the parser` reach standard output, the entry point does not flush or await standard error again, the stalled write is never released, and the injected process exit is called with status 1

#### Scenario: Stalled standard output at process exit
- **WHEN** the executable's finalization runs the fullscreen client with a fake standard output whose write stays pending forever past the 5-second deadline and standard error an independent healthy pipe
- **THEN** standard error receives `terminal output failed` and the remaining parts, the entry point does not flush or await standard output again, and the injected process exit is called with status 1

#### Scenario: Ordinary command keeps its final flush
- **WHEN** a CLI command other than the fullscreen client returns with both streams healthy
- **THEN** the entry point flushes standard output and standard error before calling the process exit with that command's status
### Requirement: Shared terminal descriptors abandoned together
When standard error does not pass the independence test, abandoning standard output or standard error SHALL give the terminal output up through both descriptors: no further transcript, draft or recovery byte to either. Native restoration and engine close SHALL still run, and the exit status SHALL be 1.

#### Scenario: Diagnostics stall on a shared terminal
- **WHEN** standard output and standard error are the same terminal, restoration succeeded, the fake standard-error writer accepts part of the diagnostics ring and never completes, the standard-output writer is healthy, and the draft holds `fix the parser`
- **THEN** after 5 seconds on the fake clock no transcript, draft or recovery write is submitted to either descriptor, the engine is closed, and the exit status is 1

### Requirement: Bounded handoff from rendering
When shutdown stops frames while a terminal write is outstanding, it SHALL start a 5-second guard on the injected clock and SHALL NOT start a restoration write beside it. On expiry the terminal output SHALL be abandoned with no further byte; native restoration, engine close, fallback to an eligible standard error and exit status 1 SHALL still happen.

#### Scenario: Frame write stalls before SIGTERM
- **WHEN** the fake terminal output accepts part of a frame and never completes it, `SIGTERM` arrives, the draft holds `fix the parser`, and standard error is a healthy independent pipe
- **THEN** no restoration write starts during the guard; after 5 seconds on the fake clock no further byte is submitted to the terminal output, native console or termios restoration runs, the engine is closed, standard error holds `terminal output failed` and the exit printout with `fix the parser`, and the exit status is 1

#### Scenario: Outstanding frame completes within the guard
- **WHEN** a frame write is outstanding when shutdown starts and completes after 2 seconds on the fake clock
- **THEN** the restoration write starts after it, the exit printout goes to standard output, and no fallback happens

### Requirement: Shutdown after terminal output is given up
Once the terminal output is given up, shutdown SHALL write nothing to that terminal through any descriptor, restoring escape sequences included. It SHALL still restore native console or termios modes, stop input, close the engine and exit nonzero. The exit printout and diagnostics SHALL go only to a standard error positively identified as a file, pipe or socket; anything else, a failed identification included, SHALL be treated as the failed terminal.

#### Scenario: Output given up with a shared standard error
- **WHEN** the output is given up while the draft holds `fix the parser` and the diagnostics ring holds engine lines, and standard error is the same terminal as standard output
- **THEN** no byte is written to standard output or standard error, native modes are restored, the engine is closed, and the client exits with a nonzero status

#### Scenario: Output given up with an independent standard error
- **WHEN** the output is given up while the draft holds `fix the parser` and the diagnostics ring holds engine lines, and standard error is a separate pipe
- **THEN** nothing is written to standard output, standard error holds `terminal output failed`, the exit printout with `fix the parser` under `draft, not sent`, and the diagnostics, and the client exits with a nonzero status

#### Scenario: Standard error opened through the controlling terminal
- **WHEN** on Linux standard output is the controlling pseudoterminal directly, standard error was opened through `/dev/tty` (different device and inode), the output is given up, and the draft holds `fix the parser`
- **THEN** standard error is treated as the failed terminal: nothing is written to either, and the client exits with a nonzero status

#### Scenario: Write-only standard error to the same Windows console
- **WHEN** on Windows standard error is a write-only handle to the same console screen buffer as standard output, so `GetConsoleMode` fails on it, and the output is given up while the draft holds `fix the parser`
- **THEN** `GetFileType` does not report a disk file or pipe, standard error is treated as the failed terminal, nothing is written to it, and the client exits with a nonzero status

#### Scenario: Windows standard error redirected to a pipe
- **WHEN** on Windows standard output is a console, standard error is a pipe, and the output is given up while the draft holds `fix the parser`
- **THEN** `GetFileType` reports a pipe, and standard error holds `terminal output failed` and the exit printout with `fix the parser`

#### Scenario: Terminal identification fails on standard error
- **WHEN** on Linux standard output and standard error are the same pseudoterminal, the output is given up, and `fstat` on standard error fails (so `isatty` is false)
- **THEN** standard error is treated as the failed terminal, nothing is written to it, and the client exits with a nonzero status

#### Scenario: Standard error identified as a pipe
- **WHEN** on Linux standard output is a pseudoterminal, `fstat` reports standard error as a FIFO, and the output is given up while the draft holds `fix the parser`
- **THEN** standard error holds `terminal output failed` and the exit printout with `fix the parser`

### Requirement: Shutdown steps and errors
Each shutdown step SHALL run even if an earlier one failed. The errors SHALL be printed after the terminal is restored, and the exit code is then 1. A failed write of the transcript or the unsent text SHALL stop printing and SHALL count as a failed step.

#### Scenario: Engine close fails
- **WHEN** closing the engine throws during shutdown
- **THEN** the transcript is still printed, the error follows the restored terminal on standard error, and the exit code is 1

#### Scenario: Restore fails partway
- **WHEN** the backend's write that leaves the alternate screen throws during the restore, the fake output accepts the normal-screen recovery write, and standard error remains writable
- **THEN** the later restore steps still run (mouse, paste and keyboard modes off, console or termios modes restored), the engine is closed, the error is printed on standard error, and the exit code is 1

#### Scenario: Restore and recovery fail on a shared terminal
- **WHEN** the backend's write that leaves the alternate screen throws during the restore, the normal-screen recovery write fails too, and standard error shares the terminal
- **THEN** no further byte is written through either descriptor, native console or termios modes are still restored, the engine is closed, and the exit code is 1

#### Scenario: Standard output closed while unsent text prints
- **WHEN** after the terminal is restored, standard output is closed while the `draft, not sent` text is being written
- **THEN** printing to standard output stops; when standard error is independent and not abandoned it holds `terminal output failed` and the `draft, not sent` part whole, and otherwise the rest is lost; and the exit code is 1

### Requirement: Diagnostics collected through shutdown
The client SHALL collect the engine's standard error until closing the engine ends, then print the ring once, its omitted count from the final ring. After the engine's exit is observed, standard output and standard error SHALL each be read until they end or 1 s (injected clock) after the exit; with no exit observed, closing ends 2 s after the kill, or at once on a Windows console termination. If standard error had not ended, the ring SHALL be followed by `engine diagnostics may be incomplete`.

#### Scenario: Diagnostics written during shutdown
- **WHEN** the user quits during a turn, the terminal is restored, and the engine writes `cancelled bash` to its standard error while cancelling the call, then exits and closes the stream
- **THEN** standard error holds `cancelled bash` in the one printed ring, after the terminal was restored

#### Scenario: Diagnostic after standard output ends
- **WHEN** at shutdown the starter observes the engine's exit and the end of its standard output together, then observes `final warning` on the separately read standard error 200 ms later (injected clock) and its end at 300 ms
- **THEN** `final warning` is in the ring, the ring is printed once with no `engine diagnostics may be incomplete`, and the transcript and unsent text follow

#### Scenario: Engine output open after exit
- **WHEN** at shutdown the engine exits but another process keeps its standard output open, and the injected clock passes 1 s
- **THEN** step 4 ends without a failure, the ring is printed once, steps 5 and 6 print the transcript and any unsent text, and the exit code is 0

#### Scenario: Engine survives the kill
- **WHEN** the engine ignores close, the shutdown limit passes, the kill is sent and no exit is observed, and the injected clock passes 2 s
- **THEN** step 4 fails with `engine did not exit after kill`, the ring is printed once, steps 5 and 6 print the transcript and any unsent text, and the exit code is 1

#### Scenario: Diagnostics stream that never ends
- **WHEN** the engine exits but its standard error stays open, and the injected clock passes 1 s
- **THEN** the ring is printed once as held, followed by `engine diagnostics may be incomplete`

### Requirement: Engine diagnostics in the fullscreen client
The fullscreen client SHALL NOT write the engine's standard error to the terminal while the screen is active. It SHALL keep the last 64 KiB in a ring, show `engine wrote diagnostics (shown after exit)` once, and after the engine is closed write the ring once to standard error through the plain safe text form, preceded by `<n> earlier bytes omitted` when it overflowed.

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

### Requirement: Shutdown stops new sends
When shutdown starts, the client SHALL stop sending `submit`, `steer`, `answer`, `select` and automatic queue dispatch before its first asynchronous step, SHALL keep applying engine events until the engine is closed, and SHALL keep the queue for the exit printout. A refused `submit`, or a refused or dropped steer, SHALL return its own text to the front of the draft; an admitted exchange ending other than `done` SHALL NOT restore its submit text; neither SHALL move the queue into the draft.

#### Scenario: Done while the reader stops
- **WHEN** `then apply the changes` is queued, the user presses Ctrl+D, and the request's `done` outcome arrives while shutdown waits for the reader
- **THEN** nothing is submitted, and the printout lists the text under `queued, not sent`

#### Scenario: Done while the engine closes
- **WHEN** two messages are queued and the `done` outcome arrives during step 4
- **THEN** nothing is submitted, and both messages are printed under `queued, not sent`

#### Scenario: Admission reply during shutdown
- **WHEN** submit `r7`, carrying no returned steer id, is pending, the user quits, `r7`'s admitted reply arrives before the engine closes, and no update or snapshot holding `r7`'s exchange arrives before step 4 ends
- **THEN** `r7` moves from pending to admitted in the model, nothing new is sent, and `r7`'s text is printed under `admitted, not yet shown (request r7)`

#### Scenario: Submit refused during shutdown
- **WHEN** submit `A` awaits admission, the queue holds `B`, the draft is `C`, the user quits, and the engine refuses `A` while closing
- **THEN** nothing is submitted, `draft, not sent` holds `A` then `C`, and `B` appears exactly once, under `queued, not sent`

#### Scenario: Cancelled end during shutdown
- **WHEN** an admitted exchange is running, the queue holds `B`, the draft is `C`, shutdown starts, and the client receives an already-published request completion with outcome `cancelled` while waiting for the input reader to stop
- **THEN** nothing is submitted, `draft, not sent` holds only `C`, the admitted prompt is not restored to the draft, and `B` appears exactly once, under `queued, not sent`

### Requirement: Admitted steers at exit
The exit printout SHALL list each admitted steer whose delivery or drop the mirror has not shown under `steer admitted, outcome not seen (request <id>)`, and the client SHALL NOT replay it.

#### Scenario: Quit before the steer is attached
- **WHEN** steer `s1` is admitted, the user quits, and the engine stops publishing updates before cancelling the exchange
- **THEN** the printout lists `s1`'s text under `steer admitted, outcome not seen (request s1)`, and when the engine recorded `s1` `failed` with `dropped: cancelled` before it closed, the next open keeps that reason and shows it under Alt+U

#### Scenario: Engine dies before settling
- **WHEN** the journal ends with `s3` admitted and no step or drop record for it
- **THEN** writing-open recovery records `s3` `failed` with `dropped: interrupted`, and Alt+U lists it

#### Scenario: Engine dies after admission
- **WHEN** steer `s2` is admitted and the engine exits with an error before any update about it
- **THEN** the printout lists `s2` under the same heading, and nothing is resent

### Requirement: Exit after an incomplete resync
When the engine closes after a `resync` whose snapshot never became readable, the exit printout SHALL show the last valid projection under `last known transcript; the session may have changed since (resync not completed)`, SHALL NOT dispatch or settle anything from it, and SHALL print each pending text exactly once.

#### Scenario: Engine dies during a backpressure resync
- **WHEN** an exchange's prompt is in the mirror, the engine sends `resync` for output backpressure and dies before the snapshot is readable
- **THEN** the printout shows that exchange under the last-known heading, and the prompt's text is not printed again under any other heading

#### Scenario: Engine dies during a rewind resync
- **WHEN** a rewind triggers `resync`, submit `r9` is pending with no reply, and the engine dies before the snapshot
- **THEN** the last-known transcript is printed with its heading, and `r9`'s text is printed once under `sent, delivery unknown (request r9)`

### Requirement: Model id in the status line
Context SHALL drop before model and effort. A model id that does not fit SHALL be cut in the middle so that no two models listed in `hello` look the same, or shown as `model <i> of <n>` when no cut does.

#### Scenario: Long ids cut at 60 columns
- **WHEN** the client is idle at 60 columns with effort `medium`, `hello` lists two 80-character ids that share their first 40 characters and end in `-a` and `-b`, the user picks the `-b` id and presses Enter before the `select` reply
- **THEN** both ids are drawn cut in the middle with their distinct ends, and the `submit` is sent only after a frame draws the `…-b` form

#### Scenario: Ids that no cut separates
- **WHEN** at 60 columns `hello` lists two 120-character ids that differ only at character 60, and the second is selected
- **THEN** the status line shows `model 2 of 2`

### Requirement: Typed answer kept at shutdown
When shutdown starts, a non-empty typed answer SHALL move to the exit printout's `answer, not sent` part in the same step, keeping its editing-budget charge, so a withdrawal during shutdown cannot drop it.

#### Scenario: Full budget and full answer at exit
- **WHEN** the draft and queue hold exactly 4 MiB, the user has typed a 65,536-byte answer, and quits before sending it
- **THEN** the queued messages, the draft and the answer are each printed once, whole, under `queued, not sent`, `draft, not sent` and `answer, not sent`

#### Scenario: Question withdrawn during shutdown
- **WHEN** the draft `half` is set aside, the user has typed `use port 8081` as an answer with no earlier answer outstanding, quits, and the engine withdraws the question while cancelling its calls
- **THEN** `answer, not sent` with `use port 8081` and `draft, not sent` with `half` each appear exactly once

#### Scenario: Withdrawn during shutdown behind an earlier answer
- **WHEN** A's answer is outstanding, the user has typed `use port 8081` into B, quits, B is withdrawn during shutdown and A's reply then arrives
- **THEN** B's answer is never sent, and `answer, not sent` with `use port 8081` and the set-aside draft each appear exactly once

### Requirement: Pending text printed once at exit
A pending send SHALL be left out of `sent, delivery unknown` only when the printed transcript holds its whole submit block (matched by the exchange's `request`) or steer block (matched by the request id in a step's `steers`) with text equal to what was sent. A block the 20,000-line cut would split SHALL be dropped from the transcript, its lines counted as omitted, and printed whole under that heading. This SHALL NOT count as the admission reply.

#### Scenario: Long pending prompt past the cut
- **WHEN** pending submit `r9` of 25,000 lines appears as an exchange in the projection and the connection closes before its reply
- **THEN** the transcript holds no line of it, the omitted count includes its lines, and all 25,000 lines appear once under `sent, delivery unknown (request r9)`

#### Scenario: Long pending prompt during an incomplete resync
- **WHEN** as above, but the connection closes during an incomplete resync whose last valid projection holds `r9`'s exchange
- **THEN** the last-known transcript holds no line of it and the full text appears once under `sent, delivery unknown (request r9)`

#### Scenario: Steer delivered before its reply
- **WHEN** pending steer `s9` is listed in a step's `steers` in the projection and the connection closes before its admission reply
- **THEN** the steer appears once, in the transcript, and not under `sent, delivery unknown`

#### Scenario: Steer delivered before its reply during an incomplete resync
- **WHEN** as above, but during an incomplete resync whose last valid projection lists `s9`
- **THEN** the steer appears once, in the last-known transcript

### Requirement: Expanded commands printed as sent
The client SHALL keep a pending submit's text byte for byte as sent. When the engine expanded it (a workspace command, or a literal `//`) into a prompt that differs from the kept text, the exit printout SHALL show the kept text under `sent, delivery unknown` through the plain safe form, never rebuilt from the recorded name and arguments; an expansion equal to the kept text SHALL follow the ordinary once-only rule.

#### Scenario: Expanded command before its reply
- **WHEN** pending submit `r9` was `/review   src/client.dart` (three spaces), its expanded exchange is in the projection, and the connection closes before the reply
- **THEN** the expanded prompt appears in the transcript, and `/review   src/client.dart` appears, spaces kept, under `sent, delivery unknown (request r9)`

#### Scenario: Literal double slash during an incomplete resync
- **WHEN** pending submit `r9` was `//etc/hosts is wrong`, the last valid projection of an incomplete resync holds its exchange with prompt `/etc/hosts is wrong`, and the connection closes
- **THEN** `//etc/hosts is wrong` appears once under `sent, delivery unknown (request r9)`

#### Scenario: Expansion equal to the sent text
- **WHEN** workspace command `review` has the body `/review`, pending submit `r9` was `/review`, its exchange with prompt `/review` is in the projection, and the connection closes before the reply
- **THEN** `/review` appears once, in the transcript, and not under `sent, delivery unknown`

#### Scenario: Windows path in a pending command
- **WHEN** pending submit `r9` was `/review C:\work\client.dart`, expanded, and the connection closes before the reply
- **THEN** standard output holds `/review C:\\work\\client.dart` under `sent, delivery unknown (request r9)`

#### Scenario: Control character in a pending command
- **WHEN** pending submit `r9` was `/review a`, ESC, `b`, expanded, and the connection closes before the reply
- **THEN** standard output holds `/review a\u{001B}b` under `sent, delivery unknown (request r9)`

### Requirement: Text not delivered at exit
In the order of *Exit printout after a failed write* (with its Windows exception), the exit printout SHALL list, each under its own heading and only when non-empty, every pending send with no reply that the printed transcript does not hold in full (`sent, delivery unknown (request <id>)`), a typed answer (`answer, not sent`), the queue (`queued, not sent`) and the draft or set-aside draft (`draft, not sent`), in the plain safe text form. The client SHALL NOT resend any of it.

#### Scenario: Engine dies while an answer is typed
- **WHEN** the engine dies while the answer editor holds `use port 8081` and the set-aside draft holds `half`
- **THEN** standard output holds `draft, not sent` with `half` and `answer, not sent` with `use port 8081`

#### Scenario: Engine dies after admitting a submit
- **WHEN** the reply admits `r4` for `fix the test`, and the engine dies before the update creating its exchange reaches the client, whether or not the exchange record was written
- **THEN** standard output holds `admitted, not yet shown (request r4)` with `fix the test`, and nothing is resent

#### Scenario: Engine dies with text not delivered
- **WHEN** the engine dies while steer `s9` with text `use the fake clock` has no reply, the queue holds `also lint` and the draft holds `half`
- **THEN** after the transcript and the resume command, standard output holds `sent, delivery unknown (request s9)` with that text, `queued, not sent` with `also lint`, and `draft, not sent` with `half`, and nothing is resent

#### Scenario: Exchange shown before the admission reply
- **WHEN** the client submits `fix the test` as `r9`, a snapshot shows the exchange whose `request` is `r9`, and the connection closes before the admission reply
- **THEN** `fix the test` appears once, in the transcript, and not under `sent, delivery unknown (request r9)`

#### Scenario: Same order during an incomplete resync
- **WHEN** as above, but the connection closes while a resync is incomplete and the last valid projection holds `r9`'s exchange
- **THEN** `fix the test` appears once, in the last-known transcript, and not under `sent, delivery unknown`
