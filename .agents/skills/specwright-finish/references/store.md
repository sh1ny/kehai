## Separate store

**Store VCS form.** For every `<sw> vcs` command on the store pass `--repo "<store toplevel>" --role store --code "<code toplevel>"`.

**Store project selection.** In a store, a fenced call is `<sw> --project "<code toplevel>" as <store login> <command...>`, with the store login chosen above, and every `<sw>` command inside it takes `--project "<code toplevel>"` too: the store holds no `VERSION`, so a leading `--project` names the code checkout whose `VERSION` the version check reads. It changes neither the working directory, the login, nor a target `--dir`, `--repo` or `--code`. For example, keep discovery inside the store, including every existing option:

```
<sw> --project "<code toplevel>" as <store login> <sw> --project "<code toplevel>" pr discover --repo <store owner>/<store name> --branch <branch> --base <store main>
```

Use the same leading `--project` on both the fence and the command for all other store PR commands and printed cleanup checks. A missing, empty or repeated leading `--project` is a usage error (exit 2); a code checkout whose `VERSION` differs from the running `sw` stops with `sw_mismatch`.

**PR transport gate.** In `finish: pr` with a separate store, before archive prompts, spec sync, changes to existing archive edits, or **Resume**, run `<sw> pr expected --transport-only --code <code toplevel> --store <store toplevel> --branch <branch>`. No login or network. `manual_store_handoff` → report “Share the planning branch `<branch>` by hand.” Leave all store files and refs as found; no automated archive, commit, validation, watch or merge. If the code PR independently merged, its code-only cleanup is allowed (`specwright-pr` **Cleanup after merge**); otherwise stop. Unreadable or mismatched transport → stop, not a handoff. `publishable` → proceed; this gate never applies to `finish: local`. In PR mode follow `specwright-pr` **Run login and host** for the configured host and ambient/fenced transport.
**Where commands run.** Git, `gh`, `<sw> as` and `<sw> vcs` commands on the store run with `<store toplevel>` as the working directory, changed into in the same call because the directory does not carry to the next one (`<sw> as` only fences the repo it starts in). Use the **Store project selection** convention on both the outer fence and any nested `<sw> pr`, preserving the store login and every repository argument. `openspec templates` and `openspec schema validate` have no root selection: run them with `<root.path>` as the working directory in the same way. `git -C` is for read-only queries only (`rev-parse`, `status`, `log`, `ls-tree`).
