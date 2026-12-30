---
name: specwright-release
description: "Prepare and publish Specwright releases through the project's `sw` binary. Batch mode collects archived notes and bumps the version on a dedicated release branch. Per-change mode bumps in each change and supports backfills. Triggers: 'prepare a release', 'publish v0.5.0', 'backfill a tag', or finish, PR watch or roadmap close offering a per-change release."
metadata:
  version: 0.46.0
---

# Specwright Release

Check release versions, prepare notes or publish after a change reaches main.

## Hard rules

**`<sw>`.** Specwright's own work runs in one binary, `sw`, which the install prompt places. Read `openspec/.specwright/VERSION` in the code checkout; it must be `x.y.z` with an optional `-<pre-release>` and `+<build>` suffix and nothing else. Any other value (a path, a space, an empty file, no file): stop before building any path and tell the user to rerun the install prompt. `<sw>` is `<home>/.specwright/bin/<VERSION>/sw` (`sw.exe` on Windows); `<home>` is `SPECWRIGHT_HOME` when set, else the user's home. Never run an `sw` found on `PATH`, another version's binary or a copy elsewhere. When that file does not exist, stop the step and tell the user to rerun the install prompt. Before the first other `<sw>` command of a run, run `<sw> version --json` with a 10-second tool timeout and stop unless it exits 0 in time and prints one JSON object whose `version` is `<VERSION>` and which reports interface 3: on any other result run no other `<sw>` command and tell the user to rerun the install prompt. A project at an older version, whose binary reports interface 2 or 1, stops the same way; tell the user to update this project. Any `<sw>` command that prints a `sw_mismatch` document (the binary and the project's `VERSION` differ) stops the step the same way, showing its `message`. Every `<sw>` command prints one JSON document unless its section says otherwise.

Run it from the code checkout as `<sw> release [--dir <repo>] <sub>`; it prints one JSON document. Exit 0 = done, 1 = stop (show its `message`), 2 = usage error, 3 = a git or `gh` network call failed or was refused.

Acts only with `release.enabled: true` in `openspec/specwright.yaml`; otherwise do nothing and mention no release.

Read `release.mode`: omitted means `per-change`; `batch` separates preparation and publication from changes. An unknown mode stops the release. In batch mode ignore `release.auto`. Never prepare or publish merely because a change or milestone finished.
Never move or delete a published tag, use `--force` or `--tags`, push main, tag the store, or publish without `release.enabled`. Only an explicit batch handoff pushes a release branch.

## Settings

```yaml
release:
  enabled: false                      # opt in
  mode: per-change                     # batch = prepare a release explicitly
  version_scheme: numeric            # numeric | semver | calver
  version_files:                      # path or glob -> regex; the first is the primary
    VERSION: '^(\d+\.\d+\.\d+)$'
  tag: "v{version}"
  github_release: true                # also create the GitHub release from the tag's message
  auto: false                         # per-change: true = publish without asking after PR merge, not local merge
```

Per-change bump and publish refuse `pr.merge_method: rebase`.

`release.version_files` patterns are JavaScript regular expressions, read in Unicode and multiline mode (ADR 0037): `^` and `$` match at each line, also before a CRLF. Python-only syntax (`(?P<name>`, `\A`, `\Z`, `(?i)`) is refused with `bad_version_files`, naming the entry, before anything is read or written. Each pattern has exactly one capture group, the version.

Use the configured `release.version_scheme` to choose a target. `numeric` (the default) keeps `MAJOR.MINOR.PATCH`. `semver` accepts SemVer 2.0.0, including prerelease and build identifiers; build metadata alone is not a bump. `calver` accepts `YYYY.MM.PATCH` with months `01`–`12`. Capture the entire version in each `version_files` pattern (for a file containing only the version, `^(\S+)$` works with any scheme). `sw` validates the syntax independently of the capture. Tags and batch notes keep the exact version spelling. This setting does not affect the installed Specwright version.

Read only applicable references, relative to this installed `SKILL.md`. If a required file cannot be read, stop, name it and tell the user to reinstall; do not use another install.

## Routing

| Mode | Reference | When |
|---|---|---|
| bump | [Bump](references/bump.md) | Per-change version bump or check. |
| prepare | [Prepare](references/prepare.md) | Prepare or ship a batch candidate. |
| notes | [Release notes](references/notes.md) | Write or check release notes. |
| publish, backfill | [Publish](references/publish.md) | Publish a version on main. |
| backfill | [Backfill](references/backfill.md) | On request for an older per-change release. |
| * | [Stops](references/stops.md) | Read after a release command stops. |
