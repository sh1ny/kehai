# Separate planning repository

Load only after `openspec list --json` and the Git probes identify a different common directory. The store's resolved Git toplevel is the planning repo. Announce `Code repo: <toplevel>; planning repo: <toplevel> (store <root.store_id>)` once. Derive `<P>` as `<root.path>/openspec` relative to the store toplevel. Use `<P>/...` for planning paths when staging or reading its Git tree.

Use the code checkout's version-matched `<sw>`. For calls started from the store that need the project stamp, use leading `--project <code toplevel>`; this selects only the version, not cwd, repository or login. The calling procedure supplies the store's command form, working directory and bound account. Apply its own branch and transport checks before writes. Do not write to a referenced store.
