## GitButler settings

Before any push, run `pr.validate` if set (in the store: `planning_store.validate`). If it fails, fix or stop; never push red. **On GitButler** (`vcs: gitbutler`), read `validate` from `<sw> pr context --code <code toplevel> --branch <branch>` right before each run, never from the settings file and never from an earlier read (a pre-ship review or fix round can pass between them). A `settings_not_pinned` (exit 1: the work-tree settings are not the change branch's committed copy) stops before the command runs; show its `message`.

On GitButler `<sw> pr context --code <code toplevel> --branch <branch>` supplies the pinned settings; omitting `--branch` on a merge-settings read is usage exit 2. A `settings_not_pinned` stops ship.
