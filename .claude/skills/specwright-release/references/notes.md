## Release notes

Notes come from `## Release Notes` in each archived `proposal.md`, read at the release commit in per-change mode or at preparation in batch mode. Write a summary of at most 600 characters. Follow it with one or more of `### Added`, `### Changed`, `### Fixed` and `### Removed`, each at most once. Use list items (`-`, `*` or `+` and a space) of at most 500 characters; indent continuations. The section ends at the next `##` heading or end of file. Blank lines and HTML comments are ignored. A missing summary or item, an unknown heading, or prose under a list heading invalidates the section.

```markdown
## Release Notes

One or two sentences saying what this release brings.

### Added

- New `--dry-run` flag on publish
```

An item without an issue or PR reference (`#<n>` or `<owner>/<repo>#<n>` outside a code span) gets its change's PR appended as ` (#<pr>)` when known. The notes list `Added:`, `Changed:`, `Fixed:` and `Removed:` in change order, with 150 items at most followed by `…and <n> more items` if needed. `Changes:` lists fallbacks for changes without a valid section. It includes at most 100 entries; with more than 100, list only the first 100 names and append `…and <n> more`.

In per-change mode, use the summary from the change whose archived `tasks.md` has a ticked `<sw> release bump --to <version>` and a valid section. With none or several, use the last valid section. Per-change bump updates that summary for the whole release. In either mode, check after each edit with `<sw> release notes --proposal <proposal.md>`, where `<proposal.md>` is `<P>/changes/<change>/proposal.md` in the planning repo (in the store for a store-backed project). Run from the code checkout so the command uses its installed `sw`. This subcommand reads no Git, network or settings. It returns the summary and item lines on exit 0, section errors with line numbers or `no_release_notes` on exit 1, and a missing file on exit 2.

A missing or invalid section falls back to its Why line when available; an oversized batch proposal falls back to its name. Report `warnings` from batch `prepare` or per-change `status` and `publish`. Batch notes with changes begin `Changes in <tag>:` instead of taking a proposal's summary. An empty range says `No change was archived in this release (<tag>).`
