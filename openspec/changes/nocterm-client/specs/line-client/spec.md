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

### Requirement: Answering prompts
The client SHALL keep one active prompt, by key, and a FIFO of pending ones. An arrival never replaces the active prompt: it is queued and shown as a one-line notice. Input answers only the active prompt. The client blocks another answer while its in-flight flag is set. Known gap, kept unchanged: withdrawal clears that flag, and a late refusal for a withdrawn prompt can clear it again after the next prompt has been answered, allowing another answer for that same active prompt before its first reply arrives. A refusal keeps the prompt active. Acceptance or `withdraw` removes that key and activates the next. Permission: `1`/`y`/`allow`, `2`/`n`/`deny`; questions: number, choice or allowed text.

#### Scenario: Allow a command
- **WHEN** a permission prompt for `bash` `dart analyze` is shown and the user types `1`
- **THEN** the client sends `answer` `allow` for that key, and the call runs

#### Scenario: Two permission prompts
- **WHEN** permission prompts for `bash` `dart analyze` (key A) and `write` `lib/a.dart` (key B) arrive together while A is active, and the user types `1`, then `2`
- **THEN** B is shown only as `queued: write lib/a.dart`, `1` is sent as `answer` `allow` for A alone, B then becomes active with its own choice menu, and `2` denies B

#### Scenario: Refused answer keeps the active prompt
- **WHEN** an answer to the active key A is refused by the engine while key B is queued
- **THEN** the refusal is shown, A stays active, and B stays queued

#### Scenario: Withdrawal advances the queue
- **WHEN** the queued key B is withdrawn, and then the active key A is withdrawn while key C is queued
- **THEN** B is removed without ever becoming active, and when A is withdrawn C becomes the active prompt

#### Scenario: Invalid choice
- **WHEN** a question offers `1) bash 2) pwsh` without free text and the user types `zsh`
- **THEN** the client shows `answer must be one of: bash, pwsh` and asks again

#### Scenario: Late refusal after a withdrawal
- **WHEN** the client sends an answer for active key A, A is withdrawn before that answer's reply, B becomes active and the user answers B, and A's refusal then arrives
- **THEN** two answers were outstanding, the line client treats A's refusal as settling B's answer and clears B's in-flight flag, B stays active, and when the user gives another valid answer for B before B's first reply arrives the line client sends it too, so two answers for B are outstanding while B stays active; the engine's own handling of every answer is unchanged

### Requirement: Ctrl-C
Ctrl-C while an exchange runs or a prompt is open SHALL send `interrupt` once and print `interrupting…`; further Ctrl-C until the exchange ends does nothing more. Known gap, kept unchanged: the guard belongs to the exchange, not to the interrupt's reply, so when an exchange ends before its interrupt's reply, a Ctrl-C in the next exchange sends a second `interrupt` while the first is outstanding. Ctrl-C at an idle prompt exits the client. On exit the client closes the engine's input, waits up to 15 s for it to exit, then kills it. The 15 s exceed an agent job's nominal 13 s shutdown, so an engine that exits in time has ended its child engines; one that takes longer is still killed, and a child it had not ended can survive.

#### Scenario: Interrupt a running exchange
- **WHEN** the user presses Ctrl-C twice while a `bash` call runs
- **THEN** exactly one `interrupt` is sent, the call line shows `cancelled`, and the `> ` prompt returns

#### Scenario: Engine stuck on exit
- **WHEN** the user exits and the engine has not exited 15 s after its input closed
- **THEN** the client kills the engine process and exits

#### Scenario: Engine ending its agents on exit
- **WHEN** the user exits while an agent job runs whose child ignores its soft stop and SIGTERM and has started a job in a session of its own
- **THEN** the engine waits out the 5 s soft stop, terminates the child and that job's process group, and finishes its shutdown in under 15 s, so the client never kills it and neither process survives

#### Scenario: Interrupt across exchanges
- **WHEN** the user presses Ctrl-C while exchange A runs, A's completion arrives before that `interrupt`'s reply, the user submits B, and presses Ctrl-C while A's `interrupt` reply is still outstanding
- **THEN** a second `interrupt` is sent, so two are outstanding; `interrupting…` is printed once per send; successful interrupt replies produce no further output and neither changes the line client's state for B; the engine interrupts B if it is still running when the second `interrupt` is handled
