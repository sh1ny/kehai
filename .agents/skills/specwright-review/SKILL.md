---
name: specwright-review
description: "Reviewer routes and the pre-ship review for Specwright changes. Chooses a built-in CLI, a registered custom command, or the specwright-reviewer subagent from review.order. Uses sw to run bounded reviews and fail closed on invalid results. Pre-ship reviews main...<change branch tip>, blocks on P0/P1 findings, and governs fixes, waivers and spec amendments. Triggers: 'review before ship', FULL design or roadmap baseline review, and pre-ship calls from specwright-commit, specwright-pr and specwright-finish."
metadata:
  version: 0.46.0
---

# Specwright Review

Review designs or finished changes, check the review gate, identify archive-only commits or qualify a changed reviewer CLI.

## Hard rules

**`<sw>`.** Specwright's own work runs in one binary, `sw`, which the install prompt places. Read `openspec/.specwright/VERSION` in the code checkout; it must be `x.y.z` with an optional `-<pre-release>` and `+<build>` suffix and nothing else. Any other value (a path, a space, an empty file, no file): stop before building any path and tell the user to rerun the install prompt. `<sw>` is `<home>/.specwright/bin/<VERSION>/sw` (`sw.exe` on Windows); `<home>` is `SPECWRIGHT_HOME` when set, else the user's home. Never run an `sw` found on `PATH`, another version's binary or a copy elsewhere. When that file does not exist, stop the step and tell the user to rerun the install prompt. Before the first other `<sw>` command of a run, run `<sw> version --json` with a 10-second tool timeout and stop unless it exits 0 in time and prints one JSON object whose `version` is `<VERSION>` and which reports interface 3: on any other result run no other `<sw>` command and tell the user to rerun the install prompt. A project at an older version, whose binary reports interface 2 or 1, stops the same way; tell the user to update this project. Any `<sw>` command that prints a `sw_mismatch` document (the binary and the project's `VERSION` differ) stops the step the same way, showing its `message`. Every `<sw>` command prints one JSON document unless its section says otherwise.

Run `<sw> review <sub>` from the code checkout. No `gh` call; one JSON document per call. Exit 0 = ok, 1 = stop (show its `message`), 2 = usage error, 3 = failed review.

Keep fixed isolation, use a fresh reviewer and accept only a validated result. Exit 3 is a failed review: report the route, status and error and offer a retry; never try the next route. A failed pre-ship review stops ship and the local merge. Do not waive a finding yourself.

## Settings

Read from `openspec/specwright.yaml`; every key is optional:

```yaml
review:
  cross_model: true          # false = the specwright-reviewer subagent only, no CLI
  order: [codex, claude, omp] # built-in or registered route names; skip the current harness
  models:                    # per route; omit = the CLI's default
    omp: "@default"          # an OMP role (@slow) or provider/id
  thinking: {}               # per route: codex reasoning effort, claude/agy --effort, omp --thinking (provider/id only)
  timeout: 20m               # per review run; the reviewer is killed after it
  max_diff_kb: 1024          # pre-ship input bound (code + store diff); over it, no review runs
  preship: true              # false = no pre-ship review and no ship/merge gate
  max_preship_rounds: 2      # positive integer; stop at this many completed fix rounds
  max_revise_rounds: 2       # positive integer; consecutive roadmap baseline REVISE verdicts
  routes:
    codex:
      disable: []            # additive; never removes fixed feature disables
      args: []               # extra argv tokens, not a shell command
    claude:
      tools: [Read, Grep, Glob]
      args: []
    omp:
      tools: [read, grep, glob]
      args: []
    agy:
      args: []               # extra argv tokens only; no tools or disable keys
```

`tools` replaces the Claude/OMP tool list; an empty list means no tools. Codex and `agy` have no `tools` setting. Codex `disable` adds to its fixed feature disables; an empty list cannot restore a disabled feature. All lists contain strings. Extra `args` cannot replace or weaken fixed isolation, tool selection, model/thinking, output capture or settings. Use `review.models`, `review.thinking` and the route's `tools` instead of their CLI flags. Known unsafe tools, protected flags and their aliases (including Codex `--yolo` and `--not-so-yolo`) stop with `route_setting_unsafe`; malformed route controls stop with `bad_route_setting`. Unsupported YAML (a plain `yes` or `no` for a boolean: write `true` or `false`) stops with `bad_settings`, naming its line. Validate every route before any CLI probe, even when `cross_model: false` or another route would run.

Refuse project overrides of Codex profile or provider settings, including `model_provider`, `model_providers` and endpoint overrides. Provider `auth.command` and `notify` programs run outside the tool sandbox. Refuse OMP `fetch` both in route settings and in the fixed hook, independently of its disabled overlay.

Codex always disables `apps`, `browser_use`, `browser_use_external`, `computer_use`, `in_app_browser`, `image_generation`, `memories`, `hooks`, `plugins`, `remote_plugin`, `tool_suggest`, `skill_search`, `skill_mcp_dependency_install`, `goals` and `sleep_tool`.

OMP must be version 18.19.0 or newer; older or unparseable versions are skipped. Its fixed overlay sets `autolearn.enabled`, `memories.enabled`, `find.enabled` and `fetch.enabled` to `false`, and it uses a private session. Never remove these controls or permit user settings, extensions or skills to restore the refused capabilities.

`agy` is not in the default `review.order`. To use it as a reviewer, set `review.routes.agy.executable` in operator settings and add `agy` to the project order. Specwright validates the absolute executable outside the workspaces and never looks up `agy` on `PATH`. Missing operator approval skips the route in `select` and stops a direct `run`; an invalid configured path stops either command before a probe.

`agy` must be version 1.5.21 or newer and probes sign-in and optional `review.models.agy` through `agy models` (never reading credential files). Workspaces with `hooks.json`, `mcp_config.json`, `plugins.json`, or `plugins/` under `.agents/`, `.agent/`, `_agents/`, or `_agent/` skip `agy` in `select` (code checkout) and fail closed (`agy_workspace_config`) before launch in `run` (reviewed checkout, pre-ship snapshot, and store). It runs `stream-json` stdin/stdout with `--disable-slash-commands`, `--add-dir`, `--json-schema` (pre-ship), and a temporary `--settings` file denying `write_file(*)`, `command(*)`, `read_url(*)`, `execute_url(*)`, `download_url(*)`, and `mcp(*)`. Unblocked non-read-only tool steps in stdout stop the process and fail closed (`status: invalid`). Known limits (ADR 0048): user-level global hooks (`~/.gemini/config/hooks.json`), global plugins (`~/.gemini/config/plugins/`), global MCP servers (`~/.gemini/config/mcp_config.json`), global rules, `GEMINI.md`/`AGENTS.md`, headless conversation history, and unset-model reporting (`actual_model: unknown`); `search_web` and MCP `list_resources` can run before the stdout gate stops `agy`, so a query from a private diff can leave the machine before the run fails. A non-Gemini `review.models.agy` warns and still runs.

Read only applicable references, relative to this installed `SKILL.md`. If a required file cannot be read, stop, name it and tell the user to reinstall; do not use another install.

## Routing

| Mode | Reference | When |
|---|---|---|
| design, preship | [Routes](references/routes.md) | Before selecting a reviewer. |
| design | [Design reviews](references/design.md) | FULL design or roadmap baseline. |
| preship | [Pre-ship review](references/preship.md) | Before first ship or local merge. |
| preship/subagent | [Brief](references/brief.md) | Native reviewer only; CLI embeds it. |
| preship/subagent | [Findings schema](references/findings.schema.json) | Native reviewer only; CLI embeds it. |
| gate | [Gate](references/gate.md) | Verify recorded review at the branch tip. |
| archive-only | [Archive-only check](references/archive-only.md) | Check an archive-only push. |
| cli-version-check | [CLI version checks](references/cli-version-check.md) | Qualify a changed reviewer CLI. |

## Credits

The reviewer brief and findings format draw on compound-engineering's [`ce-code-review`](https://github.com/EveryInc/compound-engineering-plugin) skill and oh-my-pi's [`reviewer.md`](https://github.com/can1357/oh-my-pi) agent.
