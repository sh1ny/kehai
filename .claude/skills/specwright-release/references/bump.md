## bump

Per-change mode only. A tracked task in the change's last task group, committed by the orchestrator through `specwright-commit`: `<sw> release bump --to <version>` rewrites every version file and commits nothing. Verify with `<sw> release check`, which reports the target version when all files agree. Batch changes only update their proposal notes; do not run `bump`.

Two changes can bump to the same version. `<sw> release check --main <ref> --branch <branch>` compares the change branch's version with `<ref>` and refuses `version_not_ahead_of_main` if a bump is not greater. On GitButler always pass `--branch`; HEAD is the workspace. A branch that did not bump, or a `<ref>` without a readable version, passes. With `release.enabled: true`, ship and watch check against freshly fetched main from the selected code remote; local finish checks against local main.
