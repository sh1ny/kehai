## pack

`pack <name>` sets up a pack enabled after the baseline. It needs the pack enabled and installed: listed in `openspec/.specwright/packs.json`. When it is not listed, write nothing and say to add it under `packs:` in `openspec/specwright.yaml` and rerun the install prompt.

1. Read the pack's `init` `questions` and documents from `packs.json`. A missing document: tell the user to rerun the install prompt; never create it from memory.
2. Ask the questions in one batched round, each with a recommended default. The round may span several ask-tool calls; write the documents only after all are answered. In `autonomous` mode ask nothing: answer them yourself, write the answers into the pack documents and record an `agent` row for each (Decision mode).
3. Write the answers into the pack's documents without removing user content.
4. Run no review round and change no baseline verdict: `openspec/architecture-review.md` stays unchanged.
5. Commit the documents on branch `docs/pack-<name>` through Committing project files, finished per `finish` in `openspec/specwright.yaml`. Never on main.
