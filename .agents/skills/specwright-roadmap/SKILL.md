---
name: specwright-roadmap
description: "Project-level planning above OpenSpec changes: strategy, architecture baseline (foundational ADRs) and a milestone roadmap. Modes: init (turn a big project idea or brief into strategy, architecture and roadmap), next (start the next change of the current milestone, or offer close at its end), close (verify a milestone's exit criteria and plan the next one), status, pack <name> (set up an enabled, installed pack: ask its questions, write its documents). Triggers: 'set up the <name> pack', a project idea too big for one change, 'plan this project', 'create a roadmap', 'what's next on the roadmap', 'next change/milestone', 'close the milestone', 'roadmap status', or specwright-finish offering next/close."
metadata:
  version: 0.46.0
---

# Specwright Roadmap

Plan or track milestones and set up packs.

## Hard rules

**`<sw>`.** Resolve `<sw>` from the code checkout's `openspec/.specwright/VERSION`: require `x.y.z` with optional `-<pre-release>` and `+<build>` suffixes. On missing or invalid VERSION, stop before building any path and tell the user to rerun the install prompt. Use `<home>/.specwright/bin/<VERSION>/sw` (`sw.exe` on Windows), with `SPECWRIGHT_HOME` or the user's home. Never use PATH, another version or another copy. If the binary is missing, stop and tell the user to rerun the install prompt. Before the first other `<sw>` command, run `<sw> version --json` with a 10-second tool timeout. Require exit 0 in time and one JSON object with that version and interface 3. Otherwise run no other `<sw>` command and tell the user to rerun the install prompt; if the binary reports interface 2 or 1, tell them to update this project. A `sw_mismatch` document stops the step: show its `message` and tell the user to rerun the install prompt. Unless stated otherwise, expect one JSON document per command.

### Rules

Keep strategy to one page, roadmap one or two, architecture a few plus ADRs. Keep detail in changes; record lessons in Done. Never pass a user-verified criterion. Only the user parks (`VERDICT: DEFERRED`), merges (local `--no-ff` or GitHub) or removes a parking change. It is never listed in a milestone's Changes.

## Settings

Read `project:` paths from `openspec/specwright.yaml`. Defaults: `openspec/strategy.md`, `openspec/architecture.md`, `openspec/roadmap.md`, `docs/adr/`.

## Planning repo

Before any write, run `openspec list --json` from code (`--store <id>` if selected). For a null root with `Declared in` or `Invalid store declaration in`, show `message` and `fix` and stop. Run `git rev-parse --path-format=absolute --git-common-dir --show-toplevel` in code and again with `git -C "<root.path>"` plus the same arguments. No Git at root: stop and ask to initialise Git or abort. Same common dir, different tops: stop and name both worktrees and branches. Different common dirs: read the store route now. Same common dir and top: announce the code and planning tops (same repo); set `<P>` to `<root.path>/openspec` relative to that top.

Run `openspec templates` and `openspec schema validate` in `<root.path>`. **Archive name:** use `archivedAs` or `YYYY-MM-DD-<change-name>`; don't prefix an already date-prefixed name. `references:` doesn't change the root. Never write there; read only via `openspec context --json` and its fetch instructions. Report `unresolved reference: <id>` with its `fix`; never guess paths.

Read matches relative to this entry. Missing file: stop, name it and reinstall.

## Routing

| Mode | Reference | When |
|---|---|---|
| */store | [Planning repo](../specwright-branch/references/planning-repo.md) | Separate planning repo. |
| init | [Init](references/init.md) | Start planning. |
| next | [Next](references/next.md) | Start a change. |
| status, next, close | [Status](references/status.md) | Derive status. |
| status/store, next/store, close/store | [Proof](references/status-store.md) | Separate store. |
| close | [Close](references/close.md) | Finish Now. |
| pack | [Pack](references/pack.md) | Set up a pack. |
| init, close, pack | [Files](references/project-files.md) | Before writes. |
| init/store, next/store, close/store, pack/store | [Gate](references/project-store.md) | Before writes. |
| init, close, pack | [Decisions](references/decisions.md) | Before decisions. |
| init | [Strategy](references/strategy.md) | Draft strategy. |
| init | [Architecture](references/architecture.md) | Draft architecture. |
| init, close/adr-review | [Baseline review](references/baseline-review.md) | Baseline or superseding ADR. |
| init, close | [Roadmap](references/roadmap.md) | Draft milestones. |
