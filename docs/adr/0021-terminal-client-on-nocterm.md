# ADR 0021: The terminal client on nocterm

Status: accepted (design review closed by owner decision at round 260; see the change's review.md)
Supersedes: none; supplements [ADR 0004](0004-dart-native-engine-and-clients.md)

## Context

ADR 0004 makes Kehai a Dart-native headless engine with thin clients. M2 entry 4, [`nocterm-client`](../../openspec/changes/nocterm-client/design.md), adds the first fullscreen client. The line client cannot take a multi-line paste on the Windows console, where a pasted newline is Enter. The governing contract is the change's design (D1 to D8, D15, D19 to D22) and its `terminal-client` and `terminal-input` specs. This ADR records the reviewed design, not delivered behaviour.

## Decision

- **Alternate screen.** The client runs on the terminal's alternate screen and prints the transcript to the normal screen on exit.
- **nocterm, unmodified, pinned.** The client renders with `nocterm` 0.9.0, pinned exactly, because it depends on binding behaviour a minor release could change. Kehai does not patch nocterm.
- **Binding without `runApp`.** The client starts nocterm's binding directly, so nocterm's own input loop, its `~/.nocterm` files, its listening socket and its Ctrl+G handling never start.
- **Kehai owns input.** Kehai has its own terminal backend and decoder: key events with modifiers, paste events and batched Windows console reads. Nothing the client forwards to nocterm can reach nocterm's paste-to-clipboard or Ctrl+G paths.
- **The decoder stays extractable (C1).** The input decoder under `lib/src/tui/input/` imports no `kehai` library and exposes no Kehai types, so it can become a separate package under [ADR 0014](0014-reusable-building-blocks-as-separate-packages.md) when another consumer needs it.
- **Paste boundaries come only from bracketed paste markers.** Timing and newline counts never decide that input is a paste.
- **Safe text at every write.** Every terminal write goes through one styled safe-text form, so untrusted text cannot emit control sequences.
- **Renderer fallback rule.** The transcript starts as a lazy list. If the release AOT measurement misses p95 redraw ≤16 ms or p95 append ≤1.5 ms on 5,000 lines, the transcript becomes a one-pass render object inside nocterm, measured again; a second miss goes to the owner.
- **Supported terminals.** Windows Terminal, conhost and GNOME Terminal (VTE), qualified by the week-one gates. Other terminals may work but are not claimed.
- **No client history file (C30).** The client keeps no history file of its own; prompts live only in the session journal, and recall reads the current projection.

## Consequences

- The client is testable without a terminal: the decoder on byte fixtures, the model on a fake clock, the views through nocterm's test binding.
- Terminal behaviour is qualified by owner-run probe sessions that write evidence files, not by CI.
- A nocterm upgrade is a deliberate change that re-runs the binding checks.
