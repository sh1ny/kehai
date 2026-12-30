## feedback

One pass covers all expected PRs. Load Store pass before snapshots for a pair. Every `pass` takes `--branch <branch>`; pair calls use Store setup. Read only the chosen phase files.

1. **Snapshots.** In each expected open PR's repo save `<sw> as <run login> <sw> pr snapshot <pr> --repo <owner>/<name> --reviewer-config <config file>` using `reviewer_config`. `pending_review` → stop: unsubmitted review; `truncated` beyond `checks` → report lists and hand over. Read every `clipped: true` item in full with `<sw> as <run login> <sw> pr snapshot --full <item id> --repo <owner>/<name>` before step 5: judge the full body, never the shortened text. If the read fails (including `not_found`), report it as needing a manual read; neither drop nor answer it.

2. **Finish an interrupted pass first.** Run `<sw> as <run login> <sw> pr pass plan --code <code toplevel> --store <store toplevel> --code-repo <code owner/name> --change <change-name> --snapshot code=<file> --snapshot store=<file> [--owner <owner id>]` with this session's id from `pass write` if any. Repo-local: without `--store`, code snapshot only. If `record` is `false` (`status: none`, no `owned`), proceed. Else read `feedback/resume` first.

3. **Round limit.** `<sw> as <run login> <sw> pr rounds --code <code toplevel> --store <store toplevel> --branch <branch>` (repo-local: without `--store`) reads the highest `Feedback-Round: <n>` on either branch, else counts `address review feedback` commits. With no pass record, push already-committed fixes at that round that aren't on the remote, re-request review and take a fresh snapshot, even at the limit. Below `pr.max_fix_rounds` (default 2), use `feedback/fresh` and round `n+1`. At the limit never fix again: use `feedback/limit`. Judge steps 4–5 on either path. For `ask` (default) report the recurring pattern and ask about another round; for `stop` do not offer one; for `issues` follow After the limit instead of step 6.

For new items read Items and Rubric (4–5). Fresh: Intent (6). Fresh/resume: Updates (7, 9–10) and shared replies (8). Limit: After the limit; no Updates.

8. After pushes answer each handled item once in its source PR with its `--repo` and a body file. For a cross-repo fix name its commit (`both`: `link_commits` from the plan):
   - thread: `<sw> as <run login> <sw> pr reply <pr> thread <id> <root_id> <file> --rev <rev> --repo <owner>/<name> --resolve` (omit `--resolve` for needs-human, for questions back to the reviewer, and for a thread already `resolved`)
   - comment or review body: `<sw> as <run login> <sw> pr reply <pr> comment <id> <file> --rev <rev> --repo <owner>/<name>`
   Remove each body file once its `<sw> pr reply` call has run, whatever its outcome.
   Pass `--rev <the item's snapshot rev>` on every `<sw> pr reply thread|comment|resolve` call: a changed item prevents a post. Use snapshot `rev` or resumed `revision.rev`, never `--full` output. Exit 5 (the item changed): take fresh snapshots and judge the item again, as in step 1. Exit 3 (the item could not be read): stop and report; nothing was posted.
   With `pr.react` true, add `--react +1` when the finding was right (fixed, addressed differently, or valid but deferred) and `--react -1` when it was wrong (not-addressing, declined); a question gets +1, a suggestion you turn down -1. `--react` marks the thread's root comment; for a follow-up that was a finding of its own, reply in the thread without `--react` and mark the follow-up with `react <comment id>`. Needs-human items get their reaction once the user decides.
   Exit 2 means a pending review appeared - stop and tell the user. Exit 4 refused before any GitHub call; fix the argument or body file from stderr and try again. Exit 1 after a posted reply names the one step to retry (the resolution or the reaction); retry only that. Reply changes the thread rev. Retry resolution with `--rev` from a fresh snapshot only on `resolve_pending: true` (your reply last); never the judged rev or `revision.rev`. Judge any later reviewer comment first (step 4).

11. Summarize: fixed / replied / declined / dropped / needs-human (with the options and your recommendation).
