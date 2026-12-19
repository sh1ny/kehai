# Spec Delta

## Purpose

Turns raw terminal input on Windows consoles and POSIX terminals into key events with modifiers and whole paste events. The fullscreen client's multi-line composer is built on them, so a pasted or typed newline never submits a prompt by accident.

## ADDED Requirements

### Requirement: Key events carry modifiers
The input layer SHALL decode each key press into one key event naming the key and its Shift, Alt and Ctrl state. Enter SHALL be distinguishable from Shift+Enter, Ctrl+J and Alt+Enter wherever the terminal reports them distinctly. The layer decodes VT input only: win32-input-mode sequences, the kitty keyboard protocol, modifyOtherKeys and legacy sequences. On Windows the console runs in VT input mode and is read in batches of console records.

#### Scenario: Shift+Enter in win32-input-mode
- **WHEN** the console sends `ESC [ 13 ; 28 ; 13 ; 1 ; 16 ; 1 _` (Return, key down, Shift pressed)
- **THEN** the layer emits one key event `enter` with `shift` and no character input

#### Scenario: Shift+Enter in the kitty keyboard protocol
- **WHEN** the terminal sends `ESC [ 13 ; 2 u`
- **THEN** the layer emits one key event `enter` with `shift`

#### Scenario: Unknown escape sequence
- **WHEN** the terminal sends a CSI sequence the layer does not know, followed by `a`
- **THEN** the unknown sequence produces no key event and no characters in the draft, and `a` is emitted as one character event

#### Scenario: Sequence split across reads
- **WHEN** `ESC [ 13` arrives in one read and `; 2 u` in the next
- **THEN** exactly one `enter` with `shift` is emitted, after the second read

### Requirement: Reader times a trailing Esc
The input reader SHALL send the decoder an ordered stream of byte batches and `esc-timeout` tokens. It SHALL hold back a trailing ESC, sending it only with the bytes acquired after it, or as `esc-timeout` after it has waited on input for 50 ms on its injected clock with nothing acquired. Time spent waiting for handoff credit SHALL NOT count, and after credit returns the reader SHALL read what is available before it waits.

#### Scenario: Reader timeout token
- **WHEN** the reader acquires a batch ending in `ESC` and its injected clock advances 50 ms with nothing more acquired
- **THEN** it sends the bytes before the `ESC`, then `esc-timeout`, and sends no timeout when more bytes are acquired first

#### Scenario: Handoff full while a paste starts
- **WHEN** 4 batches are unacknowledged, the last acquired input ends in the `ESC` of `ESC[200~`, the rest of the paste is already available, and the client returns credit after 200 ms on the reader's clock
- **THEN** no `esc-timeout` is sent, the next batch starts with `ESC[200~`, and the paste is decoded as one paste event

### Requirement: Lone Esc
The decoder SHALL have no timer: a trailing ESC SHALL be emitted as the Esc key only on `esc-timeout`, or at once when the next byte cannot continue an escape sequence. ESC followed by a printable character SHALL be emitted as that character with Alt. Where the kitty keyboard protocol is active, its unambiguous Esc report SHALL be used and no wait applies.

#### Scenario: Lone Esc
- **WHEN** the reader acquires `ESC` and its injected clock advances 50 ms with nothing more acquired
- **THEN** the reader sends `esc-timeout`, and the decoder emits one `esc` key event, none before

#### Scenario: Alt+M across reads
- **WHEN** the reader acquires `ESC` in one read and `m` in the next before its clock advances 50 ms
- **THEN** no `esc-timeout` is sent, and one key event `m` with `alt` is emitted and no `esc`

#### Scenario: Client stalled while a paste starts
- **WHEN** the reader acquires `ESC` and then `[200~a\rb` within 50 ms, and the client's main isolate is busy for 200 ms before decoding either batch
- **THEN** the decoder emits a paste event once the end marker arrives, and no `esc` or `enter` key event

#### Scenario: Marker delivered late by the terminal
- **WHEN** the terminal delivers `ESC`, then 80 ms later `[200~a`
- **THEN** the decoder emits `esc` followed by typed keys, which is the documented limit of the support boundary

### Requirement: Paste arrives as one event
A paste SHALL be recognised only by its bracketed paste markers, whether they arrive as bytes or as characters carried in win32-input-mode key sequences, and SHALL be emitted as one paste event holding its text, with CR LF and lone CR changed to LF. Newlines inside a paste SHALL never produce Enter key events. The layer SHALL NOT guess paste boundaries from timing or read batches. A paste SHALL never write to the system clipboard.

#### Scenario: Bracketed multi-line paste
- **WHEN** the terminal sends `ESC[200~`, `a\r\n\r\nb\tc`, `ESC[201~`
- **THEN** one paste event with text `a\n\nb\tc` is emitted and no `enter` key event

#### Scenario: Paste end marker split across reads
- **WHEN** the paste end marker `ESC[201~` is split over two reads
- **THEN** the paste event is emitted once, after the second read, with no marker bytes in its text

#### Scenario: Paste spread over many reads
- **WHEN** a bracketed paste of 3,000 lines arrives split into reads of 512 records each, with a read ending right after a CR
- **THEN** exactly one paste event is emitted after the end marker, its text equals the pasted lines joined by LF, and no `enter` key event is emitted

#### Scenario: Same input, any read boundaries
- **WHEN** one byte stream holding typed keys, a bracketed paste and a final Return is fed once whole and once split at every possible byte offset into two reads
- **THEN** both feeds produce the same event sequence

#### Scenario: No clipboard write on paste
- **WHEN** any paste is received
- **THEN** the bytes written to the terminal contain no OSC 52 sequence

### Requirement: Paste without markers
The guarantee that a paste never submits applies only to input carrying the markers; on a terminal that sends none, pasted text arrives as typed keys. The client SHALL name the qualified terminals in `/help` and SHALL NOT claim paste safety for others.

#### Scenario: Terminal without paste markers
- **WHEN** a terminal that sends no bracketed paste markers pastes `a`, CR, `b`
- **THEN** the layer emits the key events `a`, Enter and `b`, as for typing

### Requirement: Paste size bound
The input layer SHALL hold at most 4 MiB of one paste. A larger paste SHALL be discarded whole up to its end marker, and SHALL produce one `paste-too-large` event naming the limit instead of a truncated paste.

#### Scenario: Oversized paste
- **WHEN** a bracketed paste of 5 MiB arrives
- **THEN** no paste event is emitted, one `paste-too-large` event naming 4 MiB is emitted, and keys typed after the end marker decode normally

#### Scenario: Paste at the bound
- **WHEN** a bracketed paste of exactly 4 MiB arrives
- **THEN** one paste event holding all 4 MiB is emitted

### Requirement: Draft size bound
The composer's draft, the queued messages and every pending or undelivered sent text, with their joining separators, SHALL hold at most 4 MiB of UTF-8 text together. Input that would take them past the bound SHALL be refused whole with a notice naming the limit, and the draft stays as it was. A `submit` or `steer` whose encoded command line would exceed the 1 MiB RPC line limit SHALL NOT be sent: its text stays where it was and a notice names the limit.

#### Scenario: Paste past the draft bound
- **WHEN** the draft, queue and pending sends hold 3 MiB and a 2 MiB paste arrives
- **THEN** the draft is unchanged and the dock shows `paste refused: draft limit is 4 MiB`

#### Scenario: Steer over the line limit
- **WHEN** the queue's encoded `steer` line would be larger than 1 MiB and the user presses Alt+M
- **THEN** no `steer` is sent, the queue is unchanged, and the dock shows `message too large to send (limit 1 MiB)`

### Requirement: Composer submit and newline keys
In the composer, Enter SHALL submit the draft. Shift+Enter, Ctrl+J and Alt+Enter SHALL insert a newline. The composer hint and `/help` SHALL name the newline keys qualified for the terminal the client identified at start, and on a terminal it cannot identify `Ctrl+J`, adding `Shift+Enter` only after a Shift+Enter has arrived as a newline in this run. Pasted text SHALL be inserted at the cursor without submitting. An empty or whitespace-only draft SHALL NOT be submitted.

#### Scenario: Multi-line typed draft
- **WHEN** the user types `fix`, presses Shift+Enter, types `the test`, and presses Enter
- **THEN** one prompt `fix\nthe test` is submitted

#### Scenario: Ctrl+J where Shift+Enter is not reported
- **WHEN** the user presses Ctrl+J in the middle of `abcd` after `ab`
- **THEN** the draft is `ab\ncd` and nothing is submitted

#### Scenario: Newline hint on an unidentified terminal
- **WHEN** the client cannot identify the terminal and has received no Shift+Enter in this run, though a win32-input-mode report has arrived
- **THEN** the composer hint reads `Ctrl+J newline` and does not name Shift+Enter

#### Scenario: Newline hint from the qualification table
- **WHEN** the client identifies a terminal for which only Shift+Enter was qualified
- **THEN** the composer hint reads `Shift+Enter newline` and does not name Ctrl+J

#### Scenario: Paste never submits
- **WHEN** the user pastes 200 lines with blank lines and tabs into an empty draft
- **THEN** nothing is submitted, and pressing Enter afterwards submits exactly the pasted text

#### Scenario: Empty draft
- **WHEN** the draft holds only spaces and newlines and the user presses Enter
- **THEN** nothing is submitted and the draft is unchanged

### Requirement: Large paste chip
A paste of more than 10 lines or more than 2,000 characters SHALL show as one chip naming its line and character counts. Submitting SHALL send the full pasted text in its place, byte for byte. Backspace at the chip's end SHALL remove the whole chip. A draft whose submit line would exceed the RPC line limit SHALL NOT be sent: the draft stays and a notice names the limit.

#### Scenario: Chip expands at submit
- **WHEN** the user types `review this:`, pastes a 300-line log, and presses Enter
- **THEN** the composer shows `review this:` followed by a chip `[paste: 300 lines, <n> chars]`, and the submitted text is `review this:` followed by the 300 log lines exactly

#### Scenario: Submit over the line limit
- **WHEN** the draft's encoded `submit` line would be larger than 1 MiB
- **THEN** no `submit` is sent, the draft and its chips remain, and the dock shows `prompt too large to send (limit 1 MiB)`

#### Scenario: Deleting a chip
- **WHEN** the cursor is right after a chip and the user presses Backspace
- **THEN** the whole chip and its text are removed from the draft

### Requirement: Draft editing and history
The composer SHALL move and delete by character (grapheme) and by word, and move Up and Down by row. Up on the first row of an empty draft SHALL recall earlier prompts: those submitted in this client run, then the prompts of the session's exchanges in the tree, newest first. The client SHALL NOT write prompts to any file of its own. Ctrl+C on a non-empty draft SHALL clear it, and the next Up SHALL restore it; the full Ctrl+C rule by layer is the terminal client's.

#### Scenario: Recall history
- **WHEN** the user submitted `one` and then `two`, and presses Up twice on an empty draft
- **THEN** the draft shows `two`, then `one`

#### Scenario: Restore a cleared draft
- **WHEN** the user clears the draft `half written` with Ctrl+C and presses Up
- **THEN** the draft is `half written` again

#### Scenario: History from a resumed session
- **WHEN** a resumed session's tree holds exchange prompts `alpha` then `beta`, and the user presses Up on an empty draft
- **THEN** the draft shows `beta`, and no file is created or written by the client
