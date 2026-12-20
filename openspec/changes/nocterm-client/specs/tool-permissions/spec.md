# Spec Delta

## ADDED Requirements

### Requirement: Allow for this session
A permission prompt SHALL offer `allow-session` only when the call can carry a session grant: `read`, `write`, `edit`, `grep`, `find` or `ls` on a resolved path, on any platform; or a `bash` command on a POSIX shell that `tokenizeSimple` accepts, whose program resolves through an absolute `PATH` entry outside the workspace, and whose effective working directory is inside the workspace. Answering it allows the call as `allow` does, including the existing target-moved check.

#### Scenario: Target moved while the prompt was open
- **WHEN** the user answers `allow-session` for `write` `lib/a.dart` after `lib/a.dart` became a link elsewhere
- **THEN** the call is refused as `target moved` and no grant is installed

#### Scenario: PowerShell offers no bash session grant
- **WHEN** a PowerShell session prompts for `bash` `Get-ChildItem test`
- **THEN** the choices are `allow` and `deny` only

#### Scenario: File grant on Windows
- **WHEN** a PowerShell session prompts for `write` `lib/a.dart`
- **THEN** the choices include `allow-session`

#### Scenario: Program inside the workspace
- **WHEN** a POSIX shell prompts for `bash` `run-tool test`, the working directory is inside the workspace, and the only executable candidate on `PATH` is `/opt/bin/run-tool`, in an absolute directory outside the workspace, linked to an executable inside the workspace
- **THEN** the choices are `allow` and `deny` only

#### Scenario: Program containing a path separator
- **WHEN** a POSIX shell prompts for `bash` `tool/run.sh test`, whose program word contains a path separator and so is not looked up on `PATH`
- **THEN** the choices are `allow` and `deny` only

### Requirement: Grant lifetime
Grants SHALL live only in the engine run's memory, so a restart or resume asks again, and a rewind committed during the run SHALL clear them all.

#### Scenario: Resume asks again
- **WHEN** the user grants `allow-session` for `write` `lib/a.dart`, the granting record commits, a second write to the same resolved path runs under that grant, and the engine then restarts on the same session with an answerer attached, no matching user rule and `--yolo` off, and the model calls `write` on that unchanged resolved path again
- **THEN** the engine opens a permission prompt for the new call and does not authorize it from the previous run's granting record

#### Scenario: Rewind clears grants
- **WHEN** `dart test a.dart` was granted with prefix `dart test`, the session is rewound during the run, and the model calls `dart test b.dart`
- **THEN** a prompt is shown

### Requirement: Grant records
The granting call SHALL record `{decision: allow, by: answer, scope: session, grant: <grant>}`, where the grant holds a run-local id and its kind; a `prefix` grant also holds its match mode (`prefix` or `exact`), its words, the canonical program path and the workspace root, and a `path` grant holds the tool and the resolved path. The grant SHALL become usable only after that record is committed.

#### Scenario: Grant not yet committed
- **WHEN** a covered call is checked after the `allow-session` answer but before the granting record has committed
- **THEN** that call is prompted, not allowed by the grant

### Requirement: Covered call records
A later call the grant covers SHALL be allowed without a prompt and record `{decision: allow, by: session, grant: {id, call: <key of the granting call>, kind, …}, target: <resolved target>}`, where the grant carries every field of the granting record's grant, so the record states the whole grant, match mode included, even after the granting call is rewound.

#### Scenario: Grant reused
- **WHEN** the user answers `allow-session` for `write` `lib/a.dart`, and the model later calls `write` on `lib/a.dart` again
- **THEN** the second call runs without a prompt, and its permission record holds the grant's id, the first call's key, the kind `path`, the tool, the path and the target

#### Scenario: Covered bash record
- **WHEN** `dart test a.dart` was granted with prefix `dart test`, and the model later calls `dart test b.dart`
- **THEN** the second call's record holds the grant's id, the first call's key, kind `prefix`, match `prefix`, words `["dart","test"]`, the canonical program path and the workspace root

### Requirement: Session grant scope
A `bash` grant SHALL cover a word prefix of a simple command, as `tokenizeSimple` defines one. It matches only a later command that is one simple command whose argv starts with that prefix (equals it, for an exact grant), whose program's canonical path equals the grant's, and whose working directory's real path is inside the workspace; it need not be the granting directory. A file tool grant covers the same tool on the same resolved path.

#### Scenario: Prefix covers arguments
- **WHEN** `dart test test/a_test.dart` was granted with prefix `dart test` and the model calls `dart test test/b_test.dart`
- **THEN** the call runs without a prompt, as the argv `dart`, `test`, `test/b_test.dart` started directly with no shell

#### Scenario: Another directory in the workspace
- **WHEN** `dart test a.dart` was granted with prefix `dart test` in the workspace root, and the model calls `dart test b.dart` in `packages/x`
- **THEN** the call runs without a prompt

#### Scenario: Chained command not covered
- **WHEN** `dart test a.dart` was granted with prefix `dart test` and the model calls `dart test && curl example.com`
- **THEN** a prompt is shown

#### Scenario: Pipe not covered
- **WHEN** `dart test a.dart` was granted with prefix `dart test` and the model calls `dart test | tee log.txt`
- **THEN** a prompt is shown

#### Scenario: Redirection not covered
- **WHEN** `dart test a.dart` was granted with prefix `dart test` and the model calls `dart test > out.txt`
- **THEN** a prompt is shown

#### Scenario: Substitution not covered
- **WHEN** `dart test a.dart` was granted with prefix `dart test` and the model calls `dart test $(cat list)`
- **THEN** a prompt is shown

#### Scenario: Program resolves elsewhere
- **WHEN** `dart test a.dart` was granted with prefix `dart test` and `dart` now resolves to a different canonical path
- **THEN** a prompt is shown

#### Scenario: Other file not covered
- **WHEN** `edit` was granted on `lib/a.dart` and the model edits `lib/b.dart`
- **THEN** a prompt is shown

### Requirement: Granting call bound to what was shown
When the engine offers `allow-session` for `bash`, it SHALL resolve the program and the working directory and keep their canonical paths with the prompt. A valid `allow-session` answer SHALL be accepted and close the prompt; the engine SHALL then resolve them again and deny the call with `program changed since approval` or `directory changed since approval`, recording the answer with that reason, making no grant and running nothing, when either changed.

#### Scenario: Program changes while the prompt is open
- **WHEN** the prompt for `dart test a.dart` showed program `/opt/sdk-a/bin/dart`, and before the answer `dart` resolves to `/opt/sdk-b/bin/dart`
- **THEN** the `answer` reply is `ok` and the prompt closes, the call is denied with `program changed since approval`, its permission record holds the answer and that reason, nothing runs, and no grant is made

#### Scenario: Directory changes while the prompt is open
- **WHEN** the prompt showed `in lib`, and before the answer the directory resolves to another canonical path
- **THEN** the reply is `ok`, the prompt closes, and the call is denied with `directory changed since approval` and no grant

#### Scenario: Malformed grant answer
- **WHEN** the `allow-session` answer has `prefix: 1` below the proposed count of 2
- **THEN** the reply is an error, the prompt stays open, and nothing is resolved or recorded

### Requirement: Granting edit keeps the file binding
A granting `edit` SHALL carry `sha256` under the same condition as an ordinary prompted edit, only when both the file bytes and `old` were available, and that hash SHALL cover the complete file bytes read, not only the displayed lines.

#### Scenario: Undisplayed line changed after a granting edit's approval
- **WHEN** a prompted `edit` showing lines 3 to 4 of a file is answered `allow-session`, and before the edit runs another process changes line 40 of that file
- **THEN** the call settles `denied` with `the file changed after it was approved; ask again`, and the file keeps the other change

### Requirement: Granting call runs directly
An allowed `allow-session` answer for `bash` SHALL run the call through the same checked direct start as a covered call, with the program and directory kept with the prompt, whether its record says `scope: session` or `scope: once`.

#### Scenario: Granting call runs directly
- **WHEN** the user answers `allow-session` for `dart test a.dart`
- **THEN** no shell is started, and the process is the shown program with arguments `test` and `a.dart`, checked at launch as a covered call is

#### Scenario: Table full
- **WHEN** the grant table is full and the user answers `allow-session`, recorded `scope: once`
- **THEN** the call still runs through the checked direct start, and a program changed before launch is refused with `program changed since approval`

### Requirement: Covered bash runs directly
A covered `bash` call SHALL run its tokenized argv directly, without a shell, as calls allowed by a user rule do, in the working directory the permission decision checked, with `--no-config` inserted after `rg` as for every direct start.

#### Scenario: Granted and covered rg calls
- **WHEN** `rg todo --sort path lib`, which the built-in proof does not accept because of `--sort`, prompts with the proposal `rg todo`, the user answers `allow-session`, and the model later calls `rg todo --sort path test`
- **THEN** the process-start seam sees `rg --no-config todo --sort path lib` for the granting call, with a record saying `by: answer, scope: session`, and `rg --no-config todo --sort path test` for the covered call, with a record saying `by: session` and the grant

#### Scenario: Prefix covers arguments, run directly
- **WHEN** `dart test a.dart` was granted with prefix `dart test` and the model calls `dart test -r expanded`
- **THEN** no shell is started, and the process-start seam receives the checked `dart` executable with exactly the arguments `["test", "-r", "expanded"]` in the checked working directory

### Requirement: Program checked at launch
Right before a session-granted `bash` process starts, the engine SHALL resolve the program again and take the real paths of the program and the working directory, and compare them with the canonical paths the decision checked. When the program differs it SHALL refuse with `program changed since approval`, and when the directory differs or has left the workspace with `directory changed since approval`, starting nothing. Otherwise it starts the checked candidate in the checked directory.

#### Scenario: Program changes after approval
- **WHEN** a `dart test` call is allowed by a grant bound to the canonical program `/opt/sdk/bin/dart`, and before it launches an executable named `dart` appears earlier on `PATH`, is selected by resolution, and has a different canonical path
- **THEN** the call is refused with `program changed since approval`, no process is started, and the refusal is recorded on the call

#### Scenario: Earlier candidate with the same canonical program
- **WHEN** a `dart test` call is allowed by a grant bound to the canonical program `/opt/sdk/bin/dart`, and before it launches a symlink `/opt/bin/dart` to that same executable appears earlier on `PATH`, outside the workspace, while the checked directory is unchanged
- **THEN** resolution selects `/opt/bin/dart`, its canonical path matches the grant, and the direct start succeeds with that candidate and no shell

#### Scenario: Link retargeted after approval
- **WHEN** `/opt/bin/dart` linked to `/opt/sdk-a/bin/dart` when the decision allowed a covered call, and the link is changed to `/opt/sdk-b/bin/dart` before the process starts
- **THEN** the call is refused with `program changed since approval`, and no process is started

#### Scenario: Directory replaced after approval
- **WHEN** a covered call was allowed in `packages/x`, and before it starts `packages/x` is replaced by a link to a directory outside the workspace
- **THEN** the call is refused with `directory changed since approval`, and no process is started

### Requirement: Proposed grant prefix
For a `bash` command that can carry a grant, the engine SHALL propose a prefix by one deterministic rule over the shell proof's own parse, which gives each word and whether any part of it was quoted. Starting at the second word, it takes consecutive words while each is unquoted, matches `^[a-z][a-z0-9_-]*$`, and at most 2 have been taken. It stops at the first word that fails. When it took no word, the proposal is the whole argv; otherwise it is the program and the words taken.

#### Scenario: Subcommand proposal
- **WHEN** the prompt is for `git commit -m "fix"`
- **THEN** the proposed prefix is `git commit`

#### Scenario: Two subcommand words
- **WHEN** the prompt is for `dart pub get --offline`
- **THEN** the proposed prefix is `dart pub get`

#### Scenario: Quoted subcommand
- **WHEN** the prompts are for `dart test example.dart` and for `dart "test" example.dart`
- **THEN** the first proposes `dart test`, and the second proposes the whole argv `dart test example.dart`

#### Scenario: Partly quoted word
- **WHEN** the prompt is for `dart te"st" example.dart`
- **THEN** the proposal is the whole argv, because the second word was partly quoted

### Requirement: Grant proposals keep the shell proof
Grant proposals SHALL NOT change which commands the shell proof accepts; a command it rejects SHALL get no session grant.

#### Scenario: Unquoted backslash
- **WHEN** the prompt is for `dart te\st example.dart`
- **THEN** the shell proof rejects the command, and the choices are `allow` and `deny` only

#### Scenario: Options only
- **WHEN** the prompt is for `rm -rf build`
- **THEN** the proposed prefix is all three words `rm -rf build`

### Requirement: Prefix length and exact grants
The user SHALL be able to lengthen the prefix word by word up to the whole argv, and SHALL NOT shorten it below the proposal. A prefix equal to the whole argv SHALL be an exact grant, recorded with match `exact`, which covers only the identical argv; the prompt SHALL show it as exact, distinct from a prefix grant, as *Session scope in the choice row* and *Compact session scope* present it.

#### Scenario: Bare operand
- **WHEN** the prompt is for `rm build`
- **THEN** the proposed prefix is `rm build`, which is the whole argv, so the grant would cover only `rm build`

#### Scenario: Exact grant
- **WHEN** `rm -rf build` was granted as proposed and the model calls `rm -rf build /`
- **THEN** a prompt is shown

#### Scenario: Exact and prefix grants of the same words
- **WHEN** `dart test` alone was granted as proposed, and then the model calls `dart test a.dart`
- **THEN** a prompt is shown, because that grant was recorded with match `exact`

### Requirement: Grant table bound
An engine run SHALL hold at most 256 grants. The engine SHALL reserve a slot as it chooses the granting record, before appending it, and decide the record from the reservation: with a slot the record is `scope: session`; without one the call still runs as allowed once, its record says `scope: once` with `reason: grant table full`, and the client shows a notice. A prompt otherwise eligible for `allow-session` and built while the table is full SHALL still offer it, marked `table: full`.

#### Scenario: Table fills while prompts are open
- **WHEN** the table holds 255 grants and two open prompts are both answered `allow-session`
- **THEN** the first answer processed records `scope: session` and installs a grant, the second records `scope: once` with `reason: grant table full`, and the table holds 256

### Requirement: Grant reservation owner
The tool runtime SHALL own a reservation from the gate's outcome until it is installed or released, and the granting decision SHALL reach the journal only in the call's `running` record. A call cancelled before the writer takes its `running` record at the queue head SHALL release its reservation and record no `scope: session`; a call cancelled after that keeps the installed grant, as Grant reservations states.

#### Scenario: Cancelled while the gate decides
- **WHEN** the call is cancelled after the user answered `allow-session` but before the permission stage returned
- **THEN** the reservation the late stage outcome carries is released, no record says `scope: session`, and the grant table's free slots are as before

#### Scenario: Cancelled before the running record
- **WHEN** the permission stage returned a session grant and the call is cancelled before its `running` record is submitted
- **THEN** the call's cancelled record carries `{decision: allow, by: answer, scope: none, reason: cancelled before the grant was recorded}`, no grant is installed, and the slot is free again

### Requirement: Grant generation
The grant table SHALL keep a run-local generation that each committed rewind raises. A reservation and a covered-call decision SHALL carry the generation they were made in, and the queue-head decision of the call's `running` record SHALL refuse the call with `{decision: deny, by: session, reason: grant revoked by rewind}` and install nothing when the generation has changed.

#### Scenario: Reservation older than a rewind
- **WHEN** a reservation made in generation 3 reaches its `running` record's queue-head decision after an isolated test seam advanced the grant generation to 4 between the permission decision and that decision, with no rewind committed (the production rewind refusals for a running exchange, a held reservation and a busy driver are unchanged)
- **THEN** the call is refused with `grant revoked by rewind`, it does not run, no grant is installed, and the reservation is released so the slot is free

#### Scenario: Covered call older than a rewind
- **WHEN** a covered call matched grant `g-1` in generation 3 and the same isolated seam advances the grant generation to 4 after the permission decision and before its `running` record's queue-head decision, with no rewind committed
- **THEN** the call does not start, its record says `grant revoked by rewind`, no grant is installed, and no reservation is left held

#### Scenario: Rewind after the grant was recorded
- **WHEN** a granting record committed in generation 3 and a rewind between turns raises the generation to 4
- **THEN** the grant is gone, the granting record still says `scope: session`, and the next `dart test` call prompts

### Requirement: Full grant table
For a prompt otherwise eligible for it, the `session` choice SHALL stay offered when the table is full; when it was full as the prompt opened, the prompt SHALL say `table full` without removing any part of the choice's scope. An `allow-session` answer that finds no free slot SHALL run the call once with `scope: once, reason: grant table full` and the notice `grant table full: allowed once`, whether the table filled before or during the prompt.

#### Scenario: Full table and an ineligible prompt
- **WHEN** 256 file grants are installed and a `bash` prompt opens for a PowerShell command
- **THEN** the prompt offers exactly `allow` and `deny`, with no `grant` item and no `table full` marker

#### Scenario: Table filled while the prompt was open
- **WHEN** a prompt opens with 255 grants, another answer takes the last slot, and the user then answers `allow-session`
- **THEN** the call runs once, its record says `scope: once, reason: grant table full`, and the notice says `grant table full: allowed once`

### Requirement: Grant reservations
The reservation SHALL become a grant when that record commits, and SHALL be released when the append fails or the call is cancelled before the writer takes the granting record at its queue head. Once the writer has taken it, the record SHALL be appended and, when it commits, the grant installed, even if the call was cancelled meanwhile.

#### Scenario: Append fails
- **WHEN** the granting record's append fails
- **THEN** no grant is installed, the reserved slot is free again, and the call does not run

#### Scenario: Cancel before the queue head
- **WHEN** the call is cancelled while its granting record waits behind another record in the writer's queue
- **THEN** the record is not appended, no grant is installed, and the slot is free again

#### Scenario: Cancel during a held flush
- **WHEN** the writer has taken the granting record and its flush is held, and the call is cancelled, and the flush then commits
- **THEN** the grant is installed, the call ends cancelled without running, and the record and the grant table agree

#### Scenario: Granting record survives a failed flush
- **WHEN** an `allow-session` answer's granting `running` record is written in full with its newline, the flush then fails, and the session is reopened in a new engine run
- **THEN** in the first run the reservation is released, no grant is installed and the original call does not execute; reopening succeeds and replays that line as a permission record; and in the new run a matching call that would otherwise prompt asks again

### Requirement: Grants never bypass refusals
Credential refusal, hooks, the unresolved-path refusal and the edit's file binding SHALL run as before for a call a grant covers. A grant SHALL apply only at the point where a prompt would otherwise be shown, after the built-in list, user rules and `--yolo`. Grants are not allow rules and SHALL NOT be read from or written to the user configuration file. Repository content SHALL NOT create or widen a grant.

#### Scenario: Yolo and a grant
- **WHEN** the engine runs with `--yolo`, no built-in or user rule matches, and the model calls `dart test a.dart`
- **THEN** the call runs and records `by: yolo`, and no `allow-session` is offered, because no prompt opens

#### Scenario: Yolo with a matching user rule
- **WHEN** the engine runs with `--yolo`, the user configuration holds the rule `["dart","test"]`, and on a POSIX shell the model calls the simple command `dart test a.dart` whose program resolves to an executable outside the workspace
- **THEN** the call records `by: user`, runs through the direct start as a rule-allowed call, and no prompt opens

#### Scenario: Credential file
- **WHEN** `read` was granted on a path and the same path is now a link to a credential file
- **THEN** the call is refused as a credential read and no grant is recorded on it

#### Scenario: Hook denies a covered call
- **WHEN** a deny hook refuses a `bash` call that a grant covers
- **THEN** the call is denied by the hook

### Requirement: Relayed child prompts stay two-way
A permission prompt relayed from a child engine SHALL be shown to the user with `allow` and `deny` only, as today, so no grant is made through a relay and a child's grant table stays empty unless its own client answers.

#### Scenario: Relayed prompt
- **WHEN** a child engine opens a prompt whose choices include `allow-session` and the parent relays it
- **THEN** the parent's prompt item has `choices` `["allow","deny"]`, and answering `allow` allows only that call
