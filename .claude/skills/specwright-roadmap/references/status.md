## status

**Main branches.** In `pr` mode run `<sw> vcs fetch-main` per repo (`--repo <toplevel> --role code`; store: `--repo <store toplevel> --role store --code <code toplevel>`), passing `--login <run login>` if handed one (`planning_store.login` overrides it). Use its `ref` (Git `<remote>/<main>`; jj/GitButler commit). Classify the fetch URL, not push. A handed `run login: none` means local refs only; never resolve again. Missing remote or refused/failed fetch: local `<main>`, explain staleness (`local refs only (no gh account)` when applicable). Local mode reads local `<main>`.

Archive: `git -C <planning toplevel> ls-tree -d --name-only <planning main> <P>/changes/archive/`; match the Archive name. Repo-local is **done** only with an archive on main. For stores, read Store proof.

Report, without edits: Now, status and proof per change, stale refs, exit criteria and what next would do. `VERDICT: DEFERRED` means `parked` with `Deferred to:` targets, never as active. On a parking change's own branch, say it is on its own branch and **next** starts from main once it has merged.

### Select what is next

3. Check Now first: `VERDICT: DEFERRED` in a listed change's `review.md` is `parked (listed in error)`, neither started nor counted done. Removing it from Changes is the user's planning edit. Stop: no branch, no change; never edit the roadmap.

   When every change of the Now milestone is done (planning merged, code pending, unverified or unknown is not done), report `milestone end: run close` unless an exit criterion was shown failing by **close** or reported failing by the user. Never report it with a change `parked (listed in error)`. Offer **close** and stop: start no change, create no branch, edit no file. For a shown failure, propose its gap closer; edit only once its branch gate passes. Never propose a gap-closing change for criteria nobody has shown failing.

   next starts only changes of the Now milestone. Next's agreed split waits until **close** promotes it. Pick the first planned, unarchived Now change with all prerequisites done. Never restart an archive with code pending; name its pending PR or merge. When no planned change is ready to start, report what it waits for (blocking prerequisites and their statuses) and start nothing. Status reports what it waits for when no change is ready to start.
