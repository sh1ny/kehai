## publish

Per-change: publish once the change is on main. The callers are `specwright-finish`, `specwright-pr` **watch** and `specwright-roadmap` **close**. Batch: publish only on an explicit request for a version already on main. Do not infer the target from untagged versions.

- After `finish: local`, publish only the named version and only after the maintainer confirms the main push and approves publication for the code repository, effective destination, main branch and version. Identify the destination with the local reads below. If the destination or approval is unknown, stop. If the repository, destination, branch or version changed, ask again. Use the same rule for a named retry even if `untagged --local` is empty. An older-untagged refusal does not authorize publishing the older version; report it and stop.
- Before a batch's first publication, confirm that the preceding batch, if any, was published before this one was prepared. If order is unknown, stop. A failed push that left only a local tag is still a first publication. If the tag reached the remote but GitHub release creation failed, ask the maintainer to check by hand that the intended remote has the tag with the reviewed notes. Use the local reads below to check that the current effective destination matches what they confirmed. If both checks pass, retry the same named version. Stop if either destination or the outcome is unknown or differs.

Read `<sw> pr context --code <code toplevel> --only repos` for the main branch, `github_host` and `github_fence`. Use the code remote it reports, or `origin` if omitted. For the destination checks above, read its effective fetch URL and every push URL locally from the code checkout:

```text
<sw> run --bounded --secret -- git remote get-url -- <remote name>
<sw> run --bounded --secret -- git remote get-url --push --all -- <remote name>
```

Pass the configured remote name as one argument using an argv-based tool or a quoted shell variable. Never splice it into shell source. Do not include credentials from these reads in reports or approval requests.

In fenced mode, pass the caller's bound `--login <login>` if supplied. A direct run uses `github.login` or the active gh account on the selected host; keep the `run_login` returned by the first GitHub proof for later calls. Omit `--login` in ambient mode. The ambient Git transport and `gh` credentials must be usable on that host; configure SSH separately from `gh`. The fence supplies a verified token only for HTTPS.

1. Run `<sw> release prove-main --main <main branch>` in the code checkout. A GitHub target fetches only `refs/heads/<main>` to a private ref and returns `commit`, `main_branch` and `proof`; it leaves the checkout, tracking refs, tags and `FETCH_HEAD` unchanged. It records the successful fetch in that checkout's Git metadata; re-run the proof in another checkout. A non-GitHub target returns the local main commit and no proof. Do not substitute a tracking ref, branch tip, or `FETCH_HEAD` for the returned proof.
2. Per-change, after a PR merge or at roadmap close: run `<sw> release untagged --proof <proof>` (non-GitHub: `--main <commit>`) and pass the bound `--login` when applicable. Published means a tag on the selected remote, or a local tag if the remote is absent. A local tag whose push failed is listed. Publish missing versions oldest first and stop at the first failure. `untagged --local` needs neither network nor login and prints `"tags": "local"`. Skip this step for batch or a named publication after local finish.
3. Run `<sw> release publish --version <version> --proof <proof>` (non-GitHub: `--main <commit>`; pass `--login` when applicable). Pass the proof unchanged for every version; `publish` refuses if the connection changed. A direct GitHub `publish` without a proof fetches its own. Fetch and push URLs must name the same repository. Keep the selected remote, host and URL rewrites unchanged during publication. Publish annotates and pushes only `refs/tags/<tag>`. It creates a GitHub release only for a GitHub destination with `release.github_release` enabled, if one does not already exist. A retry checks the tag before resuming.
4. Per-change, store-backed: add `--store <store toplevel>` (optional `--store-main <ref>` and `--store-prefix <P>`) to `status` and `publish`. The planning archive must reach store main before it contributes notes. The default store main comes from `planning_store.remote` and `planning_store.main_branch`. In batch mode, `status` and `publish` read the committed `release-notes/v<version>.md` instead. Publish uses its body without the `specwright-batch-main` comment. Only the code repo is tagged.

In batch mode, an existing GitHub release counts only if it is published and its body exactly matches the approved notes. The same checks apply after a create conflict or a timed-out create. `publish` never edits or publishes an existing draft.

The tagger is git's committer identity: the project's commit-identity rules apply. On jj the release fetch may write and remove its isolated Git ref, and publish writes only the annotated release tag; it never moves a branch or bookmark.

Report the tag outcome and release outcome separately. For `tag_remote: pushed`, say the tag was pushed at `release_commit`; for `existing`, say it was already on the remote. For `github_release`, report `created`, `existing`, `disabled` or `not_github` as distinct outcomes. For example: `v0.5.0: tag pushed at <sha>; GitHub release disabled` or `v0.5.0: tag already on remote at <sha>; GitHub release already exists`.

When per-change `publish` creates the tag, report each entry in `warnings` next to the release line, for example `release v0.5.0: tag pushed at <sha>, GitHub release created; warning: add-x: line 12: unknown heading 'Security'`. A re-run that finds the tag reports `warnings: []`. Batch publication does not collect notes again or repeat the preparation warnings.
