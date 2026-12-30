## CLI version checks

Before accepting a changed reviewer CLI, apply ADRs 0035 and 0036:

1. Record its version, exact argv and effective settings. Capture native tool definitions and the complete mounted-tool inventory. Prove their equivalence to the exact reviewer invocation in that version's source, accounting for diagnostic/RPC defaults, settings sources and tool mounting. Use version-matched source instrumentation when the CLI exposes no complete native capture.
2. Check refused capabilities against both captures. Add new writing, execution, network, agent-starting or memory tools to the route's refused list; extend fixed feature disables as needed. Inspect CLI option aliases and add aliases of protected flags to the static refused-flag lists.
3. Obtain direct child denied-write evidence, not a parent-relayed report. Keep all fixed isolation flags, including Codex's `--ephemeral` and `-s read-only`; request `fork_turns="none"` for the fresh child. Record the actual denied attempt and `git status --porcelain` before and after; the output must be unchanged.
4. For OMP, replay the production module with actual native tool calls. Pair every remote request with its tool error or denial; cover HTTP(S), SSH, encoded and compound targets, aliases, selectors and optional LSP actions. Count every accepted TCP connection, not only completed HTTP requests: both counters must be zero. Show successful local read, grep and glob results, including content, literal delimiters, selectors and multiple roots. Inject module-load and callback failures and prove that affected calls fail closed. Record the effective overlay, module identity/digest and matching controller receipt.
5. Model-authored lists and refusals are corroboration only. Missing proof or an infrastructure failure does not pass; stop dependent work.

Policy tests use Node 22 as development-only tooling; Node is not a production dependency. The emitted module runs in OMP's own runtime.
