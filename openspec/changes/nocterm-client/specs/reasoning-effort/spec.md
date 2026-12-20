# Spec Delta

## MODIFIED Requirements

### Requirement: Effort precedence and default
The engine SHALL resolve its starting effort once at startup: CLI, then user config, then provider default. A `select` command MAY change it later. Each exchange SHALL use the selection in force when it was admitted. Resume SHALL use the startup precedence, not old step effort or an earlier run's `select`. Without a selection, requests SHALL omit `reasoning.effort`. `none` SHALL be an explicit wire value, not an alias for omission. Repository content SHALL NOT set the effort default.

#### Scenario: Flag overrides config
- **WHEN** user config selects `medium` and the command supplies `--effort high`
- **THEN** the engine uses `high`

#### Scenario: Config alone
- **WHEN** user config selects `low` and no flag is given
- **THEN** the engine uses `low`

#### Scenario: Resume without selection
- **WHEN** a session whose last step recorded `high` is resumed with neither flag nor config effort
- **THEN** new requests omit `reasoning.effort`, and the earlier step retains `high`

#### Scenario: Explicit none
- **WHEN** the resolved effort is `none`
- **THEN** requests contain `"reasoning":{"effort":"none","summary":"auto"}` rather than omitting effort

#### Scenario: Select between exchanges
- **WHEN** the engine started with `low` and the client sends `select {effort: "high"}` while idle
- **THEN** the next exchange's requests send `high`, and the earlier exchange's steps keep `low`

#### Scenario: Select is not carried across a restart
- **WHEN** an engine run selected `high` through `select`, and the session is resumed with config `low` and no flag
- **THEN** the new run uses `low`

### Requirement: Consistent effort on requests
Every model request of an exchange SHALL send the effort that exchange was admitted with as `reasoning.effort` when selected, including tool-follow-up steps, steered steps and permitted retries, even if `select` changes the selection meanwhile. Provider-default exchanges SHALL omit that field throughout. A backend rejection of a selected effort SHALL use the existing visible provider-failure path without silent downgrade or new retry behavior.

#### Scenario: Tool round and safe retry
- **WHEN** effort is `high`, a step makes a tool call, and the following step has one permitted retry
- **THEN** the initial request, tool-follow-up request and retry each send `reasoning.effort` equal to `high`

#### Scenario: Backend rejects selected effort
- **WHEN** the backend rejects a selected effort as `invalid_request`
- **THEN** the step and exchange fail visibly through the existing failure path, with no downgrade or automatic resend

#### Scenario: Select during an exchange
- **WHEN** an exchange admitted with `medium` is running and `select {effort: "high"}` arrives before its second step
- **THEN** the second step sends and records `medium`, and the next exchange uses `high`

### Requirement: Internal agents inherit effort
Every child a parent launches SHALL inherit the effort of the exchange that launches it, including provider default, independently of role/model selection, later `select` commands or later config edits. Child requests and steps SHALL use and record it. The no-nested-agents roster policy SHALL remain unchanged. Descendants, if nested agents are ever allowed, SHALL inherit identically through the same launch argv, without per-role overrides.

#### Scenario: Parent override reaches reviewer
- **WHEN** a parent with config `low` and CLI effort `high` launches `specwright-reviewer`
- **THEN** child requests send `high` and child steps record `high`, even if the role selects another model

#### Scenario: Config changes before launch
- **WHEN** the parent resolved provider default and user config is subsequently edited to select `high` before an agent launch
- **THEN** the child still omits `reasoning.effort` and records `effort: null`

#### Scenario: Select before a launch in the same exchange
- **WHEN** an exchange admitted with `medium` launches an agent after the client sent `select {effort: "high"}`
- **THEN** the child is launched with `--effort medium`, and a child launched in the next exchange gets `--effort high`
