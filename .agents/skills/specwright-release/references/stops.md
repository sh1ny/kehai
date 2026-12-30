## Stops

Show the error and tag nothing more. None is fixed by moving, deleting or forcing a tag.

| Exit | Error | Do |
|---|---|---|
| 1 | releases disabled | do nothing |
| 1 | `rebase_merge` (per-change `bump` or `publish`): `pr.merge_method` is `rebase` | report the setting; the maintainer changes the merge method or tags by hand |
| 1 | `rebase_release_commit` (per-change release commit): fewer than two parents and no `(#<n>)` at the end of the subject, where `<n>` is one or more digits | report the commit; the maintainer tags by hand. The subject check does not prove a squash merge. |
| 1 | version files disagree | the user fixes them by hand; run `check` |
| 1 | version not on main | publish after the release commit reaches main |
| 1 | tag exists at another commit | the user fixes it by hand |
| 1 | a lightweight tag at the release commit | the user replaces it by hand with an annotated tag, or deletes it |
| 1 | `push_url_mismatch`: release fetch and push destinations disagree | use a selected remote whose URLs name the same repository |
| 1 | `release_target_changed`: the remote or binding changed | fetch a fresh proof; do not reuse an old proof |
| 1 | `tag_mismatch`: distinct annotated tag objects at the release commit | delete the local tag by hand (`git tag -d <tag>`); a re-run fetches the selected remote's |
| 1 | a `version_files` entry outside the repository, or a symlink | the user fixes `release.version_files` (list the file a link points to) |
| 1 | `bad_version_files`: a pattern that is not a JavaScript regex in Unicode mode (Python-only syntax), or with no or several capture groups | the user rewrites the entry it names |
| 1 | `bad_version_files` from bump: a version file it would rewrite is not valid UTF-8 | nothing was written; the user fixes the file's encoding, or bumps it by hand |
| 1 | `bad_settings`: a line in `openspec/specwright.yaml` the settings reader would misread (a tab indent, a key given twice, a plain `yes` or `no` for a boolean: write `true` or `false`) | the user fixes the line it names; `notes` is unaffected |
| 1 | an older per-change version is untagged | publish it first when authorized. After local finish, stop and obtain separate approval for that version. |
| 1 | `version_not_ahead_of_main`: the branch is no longer ahead of main | For `ship`, prepare a new batch above main and leave the old candidate unchanged. For a change branch, remove the bump in batch mode or rerun `bump --to` with a greater version in per-change mode. |
| 1 | `stale_batch_draft` | run `prepare --preview` against current main and reapply edits to the new draft |
| 1 | `invalid_batch_notes` from prepare | see the path or tag and the reason; fix the draft or regenerate it before preparing |
| 1 | `missing_batch_notes`, `invalid_batch_notes` or `tag_notes_mismatch` | report the committed notes path and reason; do not publish or change a tag |
| 1 | `release_is_draft` or `release_notes_mismatch` | report the draft or difference and stop. The maintainer checks the GitHub release against the approved batch notes before rerunning. |
| 3 | `tag_push_failed` | report the retained local tag and failed push. No GitHub release was created. With no remote tag, a batch retry follows the first-publication rule. Stop if remote state is unknown. |
| 3 | `release_create_failed` | report the tag on the selected remote and the failed GitHub release creation. For batch, get the maintainer's manual confirmation before retrying the same named version. |
| 3 | network or fence failure | report it; a re-run of publish resumes |
| 3 | `deadline_exceeded` or `response_too_large`: a network command exceeded its deadline or byte bound | report the call; do not retry blindly. After a cut-off write, read only from the original destination. For a batch, compare a tag to the object verified before the push, not the current local ref. An existing GitHub release counts only if it is published with the exact approved notes. |
| 3 | `state: unknown` after a cut-off write or an observed destination change | check the tag or release on the original destination by hand before re-running; do not use the new remote as proof |
