---
name: specwright-finish
description: "MANDATORY after the OpenSpec archive workflow completes: /opsx:archive, /opsx:bulk-archive, openspec-archive-change, `openspec archive`, or the user asks to archive/finish a change. Commits the archive move, then merges locally (finish: local) or pushes to the PR (finish: pr). Also handles 'the PR was merged' cleanup."
metadata:
  version: 0.46.0
user-invocable: false
allowed-tools: Bash(git *) Bash(openspec *) Bash(*/.specwright/bin/*/sw *) Bash(*/.specwright/bin/*/sw.exe *)
---

# Specwright Finish

## Hard rules

Resolve the **Planning repo** and branch first. With a separate store, run the **PR transport gate** on every entry or resume. Run the **Branch record gate** before invoking OpenSpec archive. A stop writes nothing. After the gates pass, run Steps only when the vanilla archive workflow reported success (bulk: each eligible change); an archive failure leaves nothing to commit.

**`<sw>`.** Resolve `<sw>` from the code checkout's `openspec/.specwright/VERSION`: require `x.y.z` with optional `-<pre-release>` and `+<build>` suffixes. On missing or invalid VERSION, stop before building any path and tell the user to rerun the install prompt. Use `<home>/.specwright/bin/<VERSION>/sw` (`sw.exe` on Windows), with `SPECWRIGHT_HOME` or the user's home. Never use PATH, another version or another copy. If the binary is missing, stop and tell the user to rerun the install prompt. Before the first other `<sw>` command, run `<sw> version --json` with a 10-second tool timeout. Require exit 0 in time and one JSON object with that version and interface 3. Otherwise run no other `<sw>` command and tell the user to rerun the install prompt; if the binary reports interface 2 or 1, tell them to update this project. A `sw_mismatch` document stops the step: show its `message` and tell the user to rerun the install prompt. Unless stated otherwise, expect one JSON document per command.

**Message fit.** If an archive or local merge subject does not fit, report it and the configured limit. Do not commit, merge or push. Leave any uncommitted archive edits in place. Resume after the user raises `commit.subject_limit` or chooses a shorter `commit.subject_format`.

Never commit on main. Use `<sw> vcs` for writes (`--repo <toplevel> --role code` in code); never raw Git writes.

## Settings

`finish: local` is the default; `pr` pushes the archive, never requests a merge from finish. Resolve main via `main_branch`, else main then master, else ask. Release offers respect `release.enabled` and `release.mode`.

Commit type: follow `specwright-commit`. Use the first component of the change branch prefix; map `bugfix` to `fix`, and use `chore` when the component is not a lowercase letter-only type. On a recovery branch, use the original change branch's prefix.

Archive paths, in the planning repo: `<P>/changes/<change-name>/` (now removed), `<P>/changes/archive/<archived-name>/`, and for each delta `specs/<capability-path>/spec.md` inside the archived change, the main spec `<P>/specs/<capability-path>/spec.md` it updated or created - by file, never the whole `<P>/specs/` directory. Other files are the user's: never stage them.

## Planning repo

Before any write, run `openspec list --json` from code (`--store <id>` if selected). For a null root with `Declared in` or `Invalid store declaration in`, show `message` and `fix` and stop. Run `git rev-parse --path-format=absolute --git-common-dir --show-toplevel` in code and again with `git -C "<root.path>"` plus the same arguments. No Git at root: stop and ask to initialise Git or abort. Same common dir, different tops: stop and name both worktrees and branches. Different common dirs: read the store route now. Same common dir and top: announce the code and planning tops (same repo); set `<P>` to `<root.path>/openspec` relative to that top.

Run `openspec templates` and `openspec schema validate` in `<root.path>`. **Archive name:** use `archivedAs` or `YYYY-MM-DD-<change-name>`; don't prefix an already date-prefixed name. `references:` doesn't change the root. Never write there; read only via `openspec context --json` and its fetch instructions. Report `unresolved reference: <id>` with its `fix`; never guess paths.

## Before archive or resume

**Branch record gate.** Before OpenSpec archive, read `legacy_branch` from `<sw> vcs change-branch --scope <change-name>` in the code checkout. In the planning repo, if `<P>/changes/<change-name>/specwright-branch.txt` exists, require a single short branch name ending in `/<change-name>`, followed by one newline, and require it to equal the active change branch. Reject a malformed or mismatched record before moving files. If the record is absent and the active branch differs from `legacy_branch`, stop, name the change and branch, and return to `specwright-commit` to complete the planning commit. Keep the existing archive-recovery flow on main or `chore/archive-*`: resolve the original branch separately, using the record when present.

Run the `*/store` transport gate before an archive or resume in a separate store. After a successful archive with uncommitted changes, select `fresh-local` or `fresh-pr`. When re-entering after the active directory is gone or OpenSpec reports an existing archive, use `resume` to verify the recorded archive; a missing active directory alone is not proof. For a merged PR needing cleanup, use `cleanup`.

Read only matching files relative to this installed entry. Missing file: stop, name it and reinstall.

## Routing

| Mode | Reference | When |
|---|---|---|
| */store | [Planning repo](../specwright-branch/references/planning-repo.md) | Separate planning repo. |
| */store | [Store gates and commands](references/store.md) | Before any store call. |
| */gitbutler | [GitButler](references/gitbutler.md) | GitButler only. |
| resume | [Resume](references/resume.md) | Re-enter an archive. |
| resume, fresh-local/store, fresh-pr/store | [Local merge evidence](references/merge-evidence.md) | Check first-parent history. |
| fresh-local, fresh-pr, resume | [Steps](references/steps.md) | Archive checks and commit. |
| fresh-local | [Local](references/fresh-local.md) | Then merge locally. |
| fresh-pr | [PR](references/fresh-pr.md) | Hand off to ship. |
| cleanup | [Cleanup](references/cleanup.md) | After the PR merged. |
| fresh-pr, resume, cleanup | [Run login](references/setup.md) | Before any GitHub call. |
| fresh-local, resume, cleanup | [Offers](references/offers.md) | After the change reaches main. |
