# Spec Delta

## MODIFIED Requirements

### Requirement: Client over the engine process
`kehai`, run without a subcommand, SHALL start the line client when `--line` is given or when standard input or standard output is not a terminal; otherwise it starts the fullscreen terminal client. The line client SHALL start `kehai rpc` from the same executable as a child process, with the same workspace and its session and model options. It talks to the child only through the RPC protocol. It holds no session state beyond the tree it builds from `snapshot` and `update`. If the engine sends `fatal` or exits, the client prints the cause and exits 1.

#### Scenario: Start
- **WHEN** the user runs `kehai --line --model gpt-5.5` in a workspace while logged in
- **THEN** a `kehai rpc --model gpt-5.5` child starts, and the client shows the session id, the model and a `> ` prompt

#### Scenario: Engine cannot start
- **WHEN** the user runs `kehai --line` while not logged in
- **THEN** the client prints the engine's `fatal` message, which names `kehai login openai`, and exits 1

#### Scenario: Piped input selects the line client
- **WHEN** the user runs `kehai` with standard input from a pipe
- **THEN** the line client runs, with no `--line` needed

### Requirement: Native Windows and Linux
The client and the engine SHALL run on native Windows, without WSL, and on Linux. Text is read and written as UTF-8 on both. On Windows, Ctrl-C reaches the client as a console control event and is handled as on Linux.

#### Scenario: Windows console
- **WHEN** the user runs `kehai --line` in a Windows Terminal PowerShell session and submits a prompt containing `naïve`
- **THEN** the prompt reaches the model as `naïve`, the reply streams, and Ctrl-C interrupts as on Linux

#### Scenario: Non-terminal input
- **WHEN** standard input is a pipe holding two lines
- **THEN** the client submits the first, waits for its exchange to end, submits the second, then exits at end of input
