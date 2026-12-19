# Spec Delta

## Purpose

Turns raw terminal input on Windows consoles and POSIX terminals into key events with modifiers and whole paste events. The fullscreen client's multi-line composer is built on them, so a pasted or typed newline never submits a prompt by accident.

## ADDED Requirements

### Requirement: Linux pasted control characters
Linux terminal input processing SHALL preserve a bracketed paste's control characters for the decoder without generating terminal signals, flushing pending input or suspending output: `ISIG` and `IXON` SHALL be off while the reader owns input and restored afterwards.

#### Scenario: Pasted interrupt character
- **WHEN** a Linux PTY with ordinary signal processing initially enabled runs the production backend during a turn with an empty draft, and its master writes ESC[200~, a, byte 0x03, b, ESC[201~ and then x
- **THEN** the client receives one paste containing a, byte 0x03 and b, sends no interrupt, and receives x as a typed character after the paste

#### Scenario: Ctrl+C outside a paste
- **WHEN** the same PTY sends byte 0x03 outside a paste during a running turn with an empty draft
- **THEN** exactly one interrupt is sent

#### Scenario: Pasted flow-control characters
- **WHEN** a Linux PTY with `IXON` initially enabled runs the production backend, and its master writes a bracketed paste containing a, byte 0x13, b, byte 0x11 and c
- **THEN** the client receives one paste containing all five characters in order, and no key actions

#### Scenario: Pasted stop character without a restart character
- **WHEN** the same PTY's master writes a bracketed paste containing byte 0x13 without 0x11, followed by typed x
- **THEN** the paste and x arrive, and a subsequent frame reaches the PTY master without requiring Ctrl+Q

#### Scenario: Terminal settings restored
- **WHEN** the client exits normally or through its error path
- **THEN** the original terminal signal, software flow control (`IXON`) and input translation settings are restored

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

### Requirement: Oversized escape sequence recovery
Once a CSI sequence exceeds 64 bytes, the decoder SHALL discard its remaining parameter and intermediate bytes without retaining them, consume its final byte without emitting a key, and resume ordinary decoding. A fresh ESC SHALL abandon any incomplete CSI or SS3 sequence, below the limit included, emit nothing for it, and begin a new one.

#### Scenario: Oversized unknown CSI
- **WHEN** the decoder receives `ESC[`, 80 parameter digits, `z` and then `a`, both in one read and split across the overflow boundary
- **THEN** only `a` is emitted, and the sequence buffer never exceeds 64 bytes

#### Scenario: Paste after an unterminated oversized CSI
- **WHEN** the decoder receives `ESC[`, 80 parameter digits, then `ESC[200~a\rbESC[201~`
- **THEN** exactly one intact paste is emitted, with no leaked digits, no Enter or Esc action, and no submit

#### Scenario: Paste after an incomplete SS3 prefix
- **WHEN** the decoder receives `ESC O` in one batch and `ESC[200~a\r bESC[201~` in the next
- **THEN** it emits exactly one paste containing `a\r b`, with no leaked prefix characters, no Esc or Enter action, and nothing submitted

#### Scenario: Sustained oversized CSI
- **WHEN** the decoder receives `ESC[`, 1 MiB of parameter digits, a final byte and then `a`
- **THEN** retained sequence state stays within 64 bytes throughout, and `a` is delivered

### Requirement: Reader times a trailing Esc
The input reader SHALL send the decoder an ordered stream of byte batches and `esc-timeout` tokens. It SHALL hold back a trailing ESC, sending it only with the bytes acquired after it, or as `esc-timeout` after it has waited on input for 50 ms on its injected clock with nothing acquired. Time spent waiting for handoff credit SHALL NOT count, and after credit returns the reader SHALL read what is available before it waits.

#### Scenario: Reader timeout token
- **WHEN** the reader acquires a batch ending in `ESC` and its injected clock advances 50 ms with nothing more acquired
- **THEN** it sends the bytes before the `ESC`, then `esc-timeout`, and sends no timeout when more bytes are acquired first

#### Scenario: Handoff full while a paste starts
- **WHEN** 4 batches are unacknowledged, the last acquired input ends in the `ESC` of `ESC[200~`, the rest of the paste is already available, and the client returns credit after 200 ms on the reader's clock
- **THEN** no `esc-timeout` is sent, the next batch starts with `ESC[200~`, and the paste is decoded as one paste event

### Requirement: Resize ahead of a held Esc
A latched resize SHALL be sent before a held ESC and anything acquired after it, and SHALL NOT resolve that ESC: the ESC SHALL keep its acquisition time, and its 50 ms deadline SHALL be neither restarted nor ended by the wake. On Linux, while handoff credit is exhausted, resizes SHALL only coalesce, and one resize with the latest dimensions SHALL be sent when credit returns, ahead of the held ESC; Windows keeps record order instead.

#### Scenario: Resize between a held Esc and its paste marker
- **WHEN** the reader acquires ESC at 0 ms, a resize to 50×10 at 10 ms, and `[200~` at 20 ms followed by paste content and its closing marker, with credit available
- **THEN** the decoder emits a resize to 50×10, then exactly one intact paste, in that order, and no Esc action

#### Scenario: Resize between a held Esc and its timeout
- **WHEN** the reader acquires ESC at 0 ms and a resize to 50×10 at 10 ms, and nothing follows, with credit available
- **THEN** the resize is sent at 10 ms and the decoder emits it, then Esc from an `esc-timeout` sent at 50 ms carrying acquisition time 0 ms; the resize neither restarted nor shortened the 50 ms wait

#### Scenario: Resizes while an Esc is held and credit is exhausted
- **WHEN** on Linux the reader holds an ESC, handoff credit is exhausted, the terminal reports resizes to 80×24, 60×20 and 50×10, and `[200~`, paste content and its closing marker were delivered meanwhile, and then credit returns
- **THEN** the reader retains only the held ESC, one latch and coalesced wake bytes throughout, and the decoder emits one resize to 50×10, then one intact paste, with no Esc action

### Requirement: Windows resize records keep their order
On Windows the reader SHALL NOT read ahead of console-record order. Consecutive buffer-size records with no key record between them, across a read boundary only while more records are available, SHALL collapse into one resize with the last of their dimensions, sent at that position before the following key records and ahead of a held ESC. A buffer-size record after key records SHALL be sent after them. Retained state SHALL be one latch, the held ESC and the current read's records.

#### Scenario: Consecutive resize records before a held Esc's continuation
- **WHEN** on Windows the reader holds an ESC, handoff credit is exhausted, and the console receives buffer-size records for 80×24, 60×20 and 50×10, then `[200~`, paste content and the closing marker, all before credit returns
- **THEN** the decoder emits one resize to 50×10, then exactly one intact paste, in that order, with no Esc action

#### Scenario: Resize records on both sides of a multi-batch paste
- **WHEN** on Windows the reader holds an ESC, handoff credit is exhausted, and the console receives a buffer-size record for 80×24, `[200~`, more than 512 records of paste input, a buffer-size record for 50×10 and the closing marker, all before credit returns
- **THEN** the decoder emits a resize to 80×24, then exactly one intact paste, then a resize to 50×10, in that order, with no Esc action, and the reader never retains more than one latch, the held ESC and one read of at most 512 records

### Requirement: Windows resize run closes on an empty queue
When the Windows reader observes an empty console queue after a read, it SHALL close any latched resize run and send that resize before waiting for another console event, subject to handoff credit; a later resize SHALL start a new run. A held ESC SHALL keep its acquisition time and deadline.

#### Scenario: Windows resize without keyboard input
- **WHEN** with credit available, a single buffer-size record for 50×10 ends a read, the console reports zero remaining records, and no further input arrives
- **THEN** the resize reaches the decoder and the minimum-window warning is drawn without another key, resize or shutdown

#### Scenario: Windows trailing resize run across populated reads
- **WHEN** a read ends with a buffer-size record for 80×24, the console reports more records available, and the next read holds only buffer-size records for 60×20 and 50×10 before the console reports empty
- **THEN** exactly one resize to 50×10 is emitted, no intermediate layout is drawn, and the reader retains at most one latch and one read

#### Scenario: Windows resize with a held Esc and no continuation
- **WHEN** on Windows the reader acquires ESC at 0 ms and a buffer-size record for 50×10 at 10 ms that ends its read, the console reports empty, and nothing follows
- **THEN** the resize is sent at 10 ms, and Esc follows from an `esc-timeout` sent at 50 ms carrying acquisition time 0 ms

### Requirement: Acquisition time per segment
Each byte batch SHALL be a list of segments, each carrying the acquisition time of the read that produced it. A held ESC sent with later bytes SHALL be its own segment with its own time, and `esc-timeout` SHALL carry the held ESC's acquisition time. Every read from when handoff credit runs out until the reader has seen the terminal's input empty SHALL be marked `after stall`, and a held ESC SHALL keep its read's mark.

#### Scenario: Held ESC sent with its continuation
- **WHEN** the reader acquires `ESC` at 290 ms and `[13;28;13;1;0;1_` with a following `x` at 310 ms
- **THEN** the batch holds a segment `ESC` stamped 290 ms and a segment with the rest stamped 310 ms, the Enter key takes 290 ms and the `x` key takes 310 ms

#### Scenario: Timeout carries the ESC's time
- **WHEN** the reader acquires `ESC` at 280 ms and nothing more by 330 ms
- **THEN** it sends `esc-timeout` stamped 280 ms, and the Esc key takes 280 ms

#### Scenario: Read after a credit stall
- **WHEN** credit is exhausted from 100 ms to 2,000 ms and the first read after it returns acquires `\r`
- **THEN** that segment is stamped 2,000 ms and marked `after stall`

#### Scenario: Windows backlog over three reads
- **WHEN** 1,300 console records wait when credit returns, with Enter among the last 100
- **THEN** the three reads of 512, 512 and 276 records are all marked `after stall`, and only a read after the console reports 0 waiting events is fresh

#### Scenario: POSIX backlog over two reads
- **WHEN** more bytes wait on fd 0 than one read takes when credit returns
- **THEN** both reads are marked `after stall`, and the next read is fresh only after a zero-timeout `poll` reported nothing to read

#### Scenario: Key spanning the end of the backlog
- **WHEN** the last backlog read ends in the `ESC` of a win32-input-mode Enter and the rest is acquired in the first fresh read
- **THEN** the Enter key is marked `after stall`

### Requirement: Opening marker after the Esc timeout
When the ESC of an opening paste marker was already sent as `esc-timeout`, the rest of the marker SHALL NOT open a paste: the ESC is an Esc key, and the following bytes, a Return included, are typed input.

#### Scenario: Late marker with a Return in the paste
- **WHEN** the terminal delivers `ESC`, then 80 ms later `[200~ls\r`, then `ESC[201~`
- **THEN** the decoder emits `esc`, typed keys for `[200~ls`, an Enter key, and nothing opens a paste; the composer handles that Enter as a submit, and the stray `ESC[201~` produces no key

### Requirement: Lone Esc
The decoder SHALL have no timer: a trailing ESC SHALL be emitted as the Esc key only on `esc-timeout`, or at once when the next byte cannot continue an escape sequence. ESC plus a printable character SHALL be that character with Alt, except that ESC plus `[` or `O` SHALL stay pending across batches as a sequence prefix. Where the kitty keyboard protocol is active, its unambiguous Esc report SHALL be used and no wait applies.

#### Scenario: Lone Esc
- **WHEN** the reader acquires `ESC` and its injected clock advances 50 ms with nothing more acquired
- **THEN** the reader sends `esc-timeout`, and the decoder emits one `esc` key event, none before

#### Scenario: Paste split immediately after CSI introducer
- **WHEN** the decoder receives `ESC[` in one batch and `200~a\rbESC[201~` in the next
- **THEN** it emits exactly one paste, with no Alt+`[`, Esc or Enter action, and nothing is submitted

#### Scenario: Modified key split immediately after CSI introducer
- **WHEN** the decoder receives `ESC[` in one batch and `13;2u` in the next
- **THEN** it emits exactly one Shift+Enter key event and no Alt+`[` event

#### Scenario: Alt+M across reads
- **WHEN** the reader acquires `ESC` in one read and `m` in the next before its clock advances 50 ms
- **THEN** no `esc-timeout` is sent, and one key event `m` with `alt` is emitted and no `esc`

#### Scenario: Client stalled while a paste starts
- **WHEN** the reader acquires `ESC` and then `[200~a\rb` within 50 ms, and the client's main isolate is busy for 200 ms before decoding either batch
- **THEN** the decoder emits a paste event once the end marker arrives, and no `esc` or `enter` key event

#### Scenario: Marker delivered late by the terminal
- **WHEN** the terminal delivers `ESC`, then 80 ms later `[200~a`
- **THEN** the decoder emits `esc` followed by typed keys, which is the documented limit of the support boundary

### Requirement: Esc timeout inside a paste
After `ESC[200~`, and while an oversized paste is discarded, an `esc-timeout` token SHALL produce no key: the ESC SHALL be kept as the possible start of `ESC[201~`, and when the candidate fails, only the bytes that cannot begin another closing marker SHALL become paste text, or be discarded, while the longest suffix that is a prefix of `ESC[201~` SHALL be retained, across reads and `esc-timeout` tokens.

#### Scenario: End marker delayed after its ESC
- **WHEN** a paste's text is followed by ESC, an `esc-timeout` token, and then `[201~`
- **THEN** one paste event is emitted with the text and no Esc key event

#### Scenario: ESC inside pasted text
- **WHEN** a paste holds `a`, ESC, an `esc-timeout` token, `[31mb` and then `ESC[201~`
- **THEN** one paste event is emitted whose text is `a`, ESC, `[31mb`, and no key event

#### Scenario: Recovery after an oversized paste
- **WHEN** a paste over 4 MiB is discarded, its end marker arrives split by an `esc-timeout` token, and the user then types `x`
- **THEN** one paste-too-large event is emitted, no Esc key, and `x` arrives as a typed key

#### Scenario: Literal ESC immediately before the closing marker
- **WHEN** the decoder receives `ESC[200~`, `a`, ESC, `ESC[201~` and `x`, both together and split between the two consecutive ESC bytes, with and without an `esc-timeout` token for the first ESC
- **THEN** exactly one paste event contains `a` followed by one literal ESC, no Esc key event is emitted, and `x` arrives as a typed character

#### Scenario: Overlapping closing marker during discard
- **WHEN** a paste exceeds 4 MiB and the decoder then receives ESC, `ESC[201~` and `x`
- **THEN** exactly one paste-too-large event is emitted, no Esc key event is emitted, and `x` arrives as a typed character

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

### Requirement: Resize during a paste
Resize notifications SHALL reach the decoder as tokens in acquisition order through the bounded handoff, Linux `SIGWINCH` waking the polling reader through a resize wake pipe into a one-slot latch, without waiting for keyboard input. The decoder SHALL keep at most one deferred resize during a paste or discard, replaced by each newer one, and emit it right after the paste or discard event, before decoding later input; stopping the decoder SHALL clear it.

#### Scenario: Resizes during an oversized paste
- **WHEN** a paste over the size bound is being discarded and the terminal reports 500 resizes, the last to 100×30, before the closing marker
- **THEN** the decoder's deferred slot holds one resize at a time, and after the discard notice exactly one resize to 100×30 is delivered

#### Scenario: Resize while the decoder is stalled
- **WHEN** acquisition forwards an opening marker, two resizes ending at 100×30, and a batch containing the closing marker followed by `x`, before the decoder processes any of them
- **THEN** the decoder emits exactly one paste event, one resize to 100×30 and the typed character `x`, in that order, retaining at most one deferred resize

#### Scenario: Resize while the decoder is stalled during a discard
- **WHEN** the decoder has consumed an opening marker and more than 4 MiB of paste and entered oversized-paste discard, then stops processing while acquisition forwards two resizes ending at 100×30 and a batch containing the closing marker followed by `x`, within the four-batch handoff limit
- **THEN** when processing resumes the decoder emits exactly one paste-too-large event, one resize to 100×30 and the typed character `x`, in that order, retaining at most one deferred resize

#### Scenario: Linux resize without keyboard input
- **WHEN** the production Linux reader is waiting on an idle PTY at 100×30 with handoff credit available, the PTY is resized to 50×10 and no input bytes are written
- **THEN** the decoder receives a resize to 50×10 without requiring a key or shutdown, the client draws the minimum-window warning, and stopping the reader still completes within the shutdown bound

### Requirement: Paste size bound
The input layer SHALL hold at most 4 MiB of one paste. A larger paste SHALL be discarded whole up to its end marker, and SHALL produce one `paste-too-large` event naming the limit instead of a truncated paste.

#### Scenario: Oversized paste
- **WHEN** a bracketed paste of 5 MiB arrives
- **THEN** no paste event is emitted, one `paste-too-large` event naming 4 MiB is emitted, and keys typed after the end marker decode normally

#### Scenario: Paste at the bound
- **WHEN** a bracketed paste of exactly 4 MiB arrives
- **THEN** one paste event holding all 4 MiB is emitted

### Requirement: Draft size bound
The composer's draft, the queued messages and every pending or undelivered sent text, with their joining separators, SHALL hold at most 4 MiB of UTF-8 text together. Input that would take them past the bound SHALL be refused whole with a notice naming the limit, and the draft stays as it was. A `submit` or `steer` from an explicit Enter or Alt+M whose encoded command line would exceed the 1 MiB RPC line limit SHALL NOT be sent: its text stays where it was and a notice names the limit.

#### Scenario: Paste past the draft bound
- **WHEN** the draft, queue and pending sends hold 3 MiB and a 2 MiB paste arrives
- **THEN** the draft is unchanged and the dock shows `paste refused: draft limit is 4 MiB`

#### Scenario: Steer over the line limit
- **WHEN** the queue's encoded `steer` line would be larger than 1 MiB and the user presses Alt+M
- **THEN** no `steer` is sent, the queue is unchanged, and the dock shows `too large to send in one message (limit 1 MiB)`

### Requirement: Oversized automatic dispatch
An automatic or deferred dispatch whose encoded line would exceed 1 MiB, refused at its dispatch point, SHALL move its text to the front of the draft with the size notice, since no key press is waiting on it.

#### Scenario: Deferred queue too large
- **WHEN** a 700 KiB queue is `dispatch pending`, 400 KiB is appended, and the selection is accepted and drawn
- **THEN** no `submit` is sent, and both texts move to the front of the draft with the size notice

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
A paste of more than 10 lines or more than 2,000 characters SHALL show as one chip naming its line and character counts. Submitting SHALL send the full pasted text in its place, byte for byte. Backspace at the chip's end SHALL remove the whole chip, and Alt+E there SHALL expand it into its text. A draft whose submit line would exceed the RPC line limit SHALL NOT be sent: the draft stays and a notice names the limit.

#### Scenario: Chip expands at submit
- **WHEN** the user types `review this:`, pastes a 300-line log, and presses Enter
- **THEN** the composer shows `review this:` followed by a chip `[paste: 300 lines, <n> chars]`, and the submitted text is `review this:` followed by the 300 log lines exactly

#### Scenario: Submit over the line limit
- **WHEN** the draft's encoded `submit` line would be larger than 1 MiB
- **THEN** no `submit` is sent, the draft and its chips remain, and the dock shows `prompt too large to send (limit 1 MiB)`

#### Scenario: Oversized chip expanded and cut
- **WHEN** a single 1.5 MiB paste is a chip, Enter is refused with `prompt too large to send (limit 1 MiB); Alt+E expands a paste`, and the user presses Alt+E after the chip
- **THEN** the chip becomes its text in the draft byte for byte, the budget used is unchanged, and the user can delete part of it and send the rest

#### Scenario: Deleting a chip
- **WHEN** the cursor is right after a chip and the user presses Backspace
- **THEN** the whole chip and its text are removed from the draft

### Requirement: Recalled commands shadowed by client commands
A recalled engine command whose name is a client command SHALL be placed in the draft marked, and Enter or Alt+M on it SHALL be refused with `/<name> is a client command here; the workspace command <name> cannot run from this client` until the draft is edited; the mark SHALL travel with a Ctrl+C clear and come back with its restore. `/help` SHALL say that the six client command names are reserved in this client and that a workspace command with one of them cannot run from it.

#### Scenario: Recalled workspace quit
- **WHEN** a resumed session has an exchange recorded with `command` named `quit` and the user recalls it and presses Enter
- **THEN** the client does not exit, nothing is sent, and the dock shows the shadowing notice

#### Scenario: Cleared and restored workspace quit
- **WHEN** a resumed session has an exchange recorded with `command` named `quit`, the user recalls it, clears it with Ctrl+C, restores it with Up and presses Enter
- **THEN** the client does not exit, nothing is sent, and the dock shows the shadowing notice

#### Scenario: Help in a fresh session
- **WHEN** a workspace defines a `quit` command that no exchange has used and the user opens `/help`
- **THEN** help names the six reserved client commands and says a workspace command with one of those names cannot run from this client, without listing installed workspace commands

#### Scenario: Recalled workspace effort
- **WHEN** an exchange was recorded with `command` named `effort` and arguments `high`, and the user recalls it and presses Enter
- **THEN** the effort picker does not open, nothing is sent, and the dock shows the shadowing notice; after the user edits the draft, Enter follows the ordinary rules

### Requirement: Draft editing and history
The composer SHALL move and delete by character (grapheme) and by word, and move Up and Down by row. Up on the first row of an empty draft SHALL recall earlier prompts, newest first: those of pending submits, then those of exchanges in the current valid projection. The client SHALL NOT write prompts to any file of its own. Ctrl+C on a non-empty draft SHALL clear it, and Up on an empty draft SHALL restore it; the full Ctrl+C rule by layer is the terminal client's.

#### Scenario: Recall history
- **WHEN** the user submitted `one` and then `two`, and presses Up twice on an empty draft
- **THEN** the draft shows `two`, then `one`

#### Scenario: Same text submitted twice
- **WHEN** the user submitted `again` as two separate requests, both admitted, and presses Up twice on an empty draft
- **THEN** the draft shows `again` both times

#### Scenario: Prompt removed by a rewind
- **WHEN** the user submitted `fix the parser`, its exchange completed, a rewind removed it and the replacement snapshot was applied, and the user presses Up on an empty draft
- **THEN** `fix the parser` is not recalled; Up shows the newest prompt the snapshot still holds, or nothing

#### Scenario: Text returned between clear and restore
- **WHEN** the user clears `half written` with Ctrl+C, a pending steer is refused and `use the fake clock` returns to the draft, and the user presses Up
- **THEN** the draft is still only `use the fake clock`, Up moves the cursor, and the slot still holds `half written` for an Up on an empty draft

#### Scenario: Restore a cleared draft
- **WHEN** the user clears the draft `half written` with Ctrl+C and presses Up
- **THEN** the draft is `half written` again

#### Scenario: History from a resumed session
- **WHEN** a resumed session's tree holds exchange prompts `alpha` then `beta`, and the user presses Up on an empty draft
- **THEN** the draft shows `beta`, and no file is created or written by the client

### Requirement: History traversal
While the draft is the unchanged revision Up last recalled, Up on its first row SHALL recall the next older entry. An edit, or text returned into the draft, SHALL end traversal, after which Up on a non-empty draft SHALL move the cursor. Restoring the cleared draft SHALL NOT count as traversal.

#### Scenario: Edited recall ends traversal
- **WHEN** the user submitted `one` and then `two`, presses Up on an empty draft, types `!` at the end, and presses Up
- **THEN** the draft is `two!`, Up moves the cursor, and `one` is not recalled

### Requirement: Recall from the current projection
Recall SHALL NOT offer a prompt a replacement snapshot no longer holds, and SHALL recall an exchange whose request id is a pending submit's once, as that submit. Distinct requests with the same text SHALL stay separate entries.

#### Scenario: Exchange before its admission reply
- **WHEN** the newest completed prompt is `one`, the user submits `two`, its exchange arrives in the mirror before the admission reply, and the user presses Up twice on an empty draft
- **THEN** the draft shows `two`, then `one`

### Requirement: Pending submits recalled as sent
A pending submit SHALL be recalled exactly as the user sent it, with no slash added and no command rebuilt, even when its exchange is already in the mirror; slash escaping and command rebuilding SHALL apply only to exchanges recalled from the projection.

#### Scenario: Pending escaped slash
- **WHEN** the user submits `//quit`, its exchange with prompt `/quit` arrives before the admission reply, the user presses Up on an empty draft and then Enter, and the admission reply then arrives and the submit request completes with outcome `done`
- **THEN** Up shows `//quit`, Enter queues it with no `submit` sent, and after `done` exactly one `submit` is sent, giving the model the literal prompt `/quit`

#### Scenario: Pending workspace command
- **WHEN** the user submits `/review lib/a.dart`, which awaits its admission reply, presses Up on an empty draft and then Enter, and the admission reply then arrives and the submit request completes with outcome `done`
- **THEN** Up shows `/review lib/a.dart`, Enter queues it with no `submit` sent, and after `done` exactly one `submit` is sent, which runs the `review` command with `lib/a.dart`

### Requirement: Recall within the editing budget
Recall SHALL keep no copies of submitted prompts, reading them from pending sends and the current projection. One slot SHALL hold the draft Ctrl+C last cleared, counted in the 4 MiB editing budget; the next clear replaces it, and an edit that would pass the budget SHALL empty it before being refused. Recalling a pending submit or a projected prompt that would pass the budget SHALL be refused with `draft full`, changing nothing.

#### Scenario: Pending submit too large to recall
- **WHEN** a 700 KiB submit awaits its admission reply, the queue holds 3 MiB, and the user presses Up on an empty draft
- **THEN** the recall is refused with `draft full`, and the draft, the pending text, the queue and the recall position are unchanged

#### Scenario: Clearing twice
- **WHEN** the user clears a 3 MiB draft with Ctrl+C, types a 500 KiB draft and clears it too
- **THEN** only the 500 KiB draft is kept for Up, and the budget counts 500 KiB for it

#### Scenario: Typing after clearing a full draft
- **WHEN** the user clears a 4 MiB draft with Ctrl+C and types `a`
- **THEN** the slot is emptied, the dock shows `cleared draft discarded to make room`, and the draft holds `a`

#### Scenario: Recalling a literal slash prompt
- **WHEN** the user sent `//quit`, so the exchange's prompt is `/quit`, and later recalls it from the tree
- **THEN** the draft holds `//quit`, and Enter sends the same literal prompt

#### Scenario: Recalling a workspace command
- **WHEN** an exchange was recorded with `command` named `review` and arguments `lib/a.dart`, and the user recalls it
- **THEN** the draft holds `/review lib/a.dart`

#### Scenario: Recalled arguments with leading indentation
- **WHEN** `/review` was sent with arguments recorded as four spaces, `indented example`, a newline and `next line`, and the user recalls it and presses Enter
- **THEN** the draft holds `/review`, a newline and the recorded arguments verbatim, and the engine records the same arguments again

#### Scenario: Recalled arguments with a blank first line
- **WHEN** the recorded arguments start with a newline
- **THEN** recall puts `/review`, a newline and the arguments verbatim, so the blank first line survives a resubmit

#### Scenario: Recalled arguments ending in a newline
- **WHEN** the recorded arguments are `example` followed by a newline
- **THEN** recall puts `/review`, a newline and `example` with its newline, because `/review example` and a newline would parse back without it

#### Scenario: Recalled arguments with trailing spaces
- **WHEN** the recorded arguments are `lib/a.dart` followed by two spaces
- **THEN** recall puts `/review`, a newline and the arguments, and a resubmit records `lib/a.dart` with its two spaces

#### Scenario: Recall over the budget
- **WHEN** 3.5 MiB is pending and the user presses Up on an empty draft to recall a 1 MiB tree prompt
- **THEN** the draft stays empty and the dock shows `draft full`
