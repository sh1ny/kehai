### Store pass

Before any snapshot, for a store pair run `expected` with this run's binding. No expected store PR → report the manual handoff and stop without snapshots, rounds, edits or replies. If `rounds` or any `pass` returns `manual_store_handoff` (the remote changed), stop with the same report. Include `--branch <branch>` in all `pass` calls; use the pair-wide binding flags above.

For `pass write`, set `source` to the PR that supplied the finding (`code` or `store`). Set `destination: store` only when every file is a planning file under `<P>/` in the store, `code` when all are in code, `both` for edits in each. For `both`, each edit names `repo: code` or `store` (both may have `openspec/`). `marker_ambiguous` means several archives of this change on the store branch are not on store main. If a code fix needs a planning-only `marker` removed, delete `specwright-change.yaml` in the store fix commit.

A store fix with no store PR is a branch to share by hand. On a previously store-only change a code fix makes the code PR expected. If `pass plan` says `action: ship` on the code `push` row, hand off to **ship** with the same run login to push, open the PR and request review before replying. The pass cannot complete until the PR is open.
