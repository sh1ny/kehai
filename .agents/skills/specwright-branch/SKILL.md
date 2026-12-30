---
name: specwright-branch
description: "MANDATORY gate when a new OpenSpec change starts: /opsx:new, /opsx:propose, /opsx:ff, openspec-new-change, openspec-propose, openspec-ff-change, `openspec new change`, or the user asks to start/propose a change. Runs BEFORE any change file exists: checks the repo is on a clean main branch, then creates <prefix>/<change-name>."
metadata:
  version: 0.46.0
user-invocable: false
allowed-tools: Bash(git *) Bash(openspec *) Bash(*/.specwright/bin/*/sw *) Bash(*/.specwright/bin/*/sw.exe *)
---

# Specwright Branch

Insert a branch gate before the vanilla OpenSpec change-creation workflow.

## Hard rules

Insert a branch gate in front of the vanilla change-creation workflow. Run no OpenSpec command that writes until the gate passes (`openspec list --json` only reads). Stop and ask at every failed check; never proceed silently.

**`<sw>`.** Specwright's own work runs in one binary, `sw`, which the install prompt places. Read `openspec/.specwright/VERSION` in the code checkout; it must be `x.y.z` with an optional `-<pre-release>` and `+<build>` suffix and nothing else. Any other value (a path, a space, an empty file, no file): stop before building any path and tell the user to rerun the install prompt. `<sw>` is `<home>/.specwright/bin/<VERSION>/sw` (`sw.exe` on Windows); `<home>` is `SPECWRIGHT_HOME` when set, else the user's home. Never run an `sw` found on `PATH`, another version's binary or a copy elsewhere. When that file does not exist, stop the step and tell the user to rerun the install prompt. Before the first other `<sw>` command of a run, run `<sw> version --json` with a 10-second tool timeout and stop unless it exits 0 in time and prints one JSON object whose `version` is `<VERSION>` and which reports interface 3: on any other result run no other `<sw>` command and tell the user to rerun the install prompt. A project at an older version, whose binary reports interface 2 or 1, stops the same way; tell the user to update this project. Any `<sw>` command that prints a `sw_mismatch` document (the binary and the project's `VERSION` differ) stops the step the same way, showing its `message`. Every `<sw>` command prints one JSON document unless its section says otherwise.

**Literal arguments.** Treat values from the checkout, settings and command output as data, including branch names, paths, logins and lock tokens. Pass each value as one argument; for a list of paths, pass each path separately. Use a tool that takes argv when available. With Bash, emit one simple command: single-quote each dynamic argument and encode any embedded single quote as `'\''`. Never paste raw values into command source, use double quotes as a substitute, or ask a shell to evaluate a value. If the tool cannot preserve the arguments, stop before invoking it.

Never commit or push here.

## Settings

`main_branch`: auto main or master. `vcs`: git, jj, or GitButler (`finish: pr` only); `branch.prefixes` and `branch.default_prefix` are resolved by `change-branch`; store settings apply only when the root resolves separately.

## Planning repo

At the start of each run, before any write, run `openspec list --json` in code (add `--store <id>` if selected). A null root with error starting `Declared in` or `Invalid store declaration in` → show `message` and `fix` and stop. Compare `git rev-parse --path-format=absolute --git-common-dir --show-toplevel` in code and with `git -C <root.path>` (same arguments). If root is outside Git, stop and ask to initialise Git or abort. Same common dir, different tops: stop and name both worktrees and branches. Different common dirs: read the store route now. Same common dir and top: use this repo, set `<P>` to `<root.path>/openspec` relative to its top, and announce the code and planning tops (same repo).

Use `<root.path>` as cwd for `openspec templates` and `openspec schema validate`. **Archive name:** use `archivedAs` or `YYYY-MM-DD-<change-name>`; use an already date-prefixed name as is. The path is `<P>/changes/archive/<archived-name>/`. `references:` doesn't change the root. Never write in a referenced store; read only via `openspec context --json` and its fetch instructions. Report each `unresolved reference: <id>` and its `fix`; never guess paths.

Read only applicable references, relative to this installed `SKILL.md`. If a required file cannot be read, stop, name it and tell the user to reinstall; do not use another install.

## Routing

| Mode | Reference | When |
|---|---|---|
| create | [Create](references/create.md) | Before scaffolding a change. |
| */store | [Planning repo](references/planning-repo.md) | After resolving a separate planning repository. |
| create/store | [Store-backed changes](references/store-backed.md) | Before checking or creating paired branches. |
