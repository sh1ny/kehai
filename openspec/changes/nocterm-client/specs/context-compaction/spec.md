## MODIFIED Requirements

### Requirement: Native boundary and lineage
Requests SHALL select the latest committed completed compaction item before checking compatibility, then retain its suffix. Provider, route, model and captured instruction/tool identity SHALL match for the boundary and every opaque suffix compaction item. A suffix reasoning item of a step recorded under another model of the same provider and route SHALL be left out, whatever else in its lineage differs; any other mismatch of a suffix reasoning item SHALL stop as a compaction item does. Mismatch SHALL stop visibly: no older-boundary fallback, cross-lineage ciphertext or silent prefix resurrection. Canonical history SHALL remain intact.

#### Scenario: Two compaction items
- **WHEN** a completed response holds compaction A, message READY and compaction B
- **THEN** subsequent conversation input begins at B, omits A and READY, and retains every later item

#### Scenario: Rewind across boundary
- **WHEN** rewind removes the turn containing B
- **THEN** replay chooses the latest surviving boundary and validates compatibility, or uses full surviving history if no boundary exists, without restoring removed items

#### Scenario: Changed model or instructions
- **WHEN** the selected model or captured instruction/tool identity differs from a surviving compaction boundary
- **THEN** the request stops with an incompatible-continuity message naming rewind-before-boundary or new-session recovery, and no opaque item is sent to the new lineage

#### Scenario: Suffix reasoning from another model
- **WHEN** the boundary and its suffix compaction items match the request's lineage, and a suffix reasoning item was recorded under another model of the same provider and route
- **THEN** that reasoning item is left out and the request is sent

### Requirement: Preserved state and safe absence
Compaction SHALL NOT mutate scratch, full results, handles, canonical history, request admission/outcomes or child/job correlation. Scratch SHALL remain verbatim agent-owned state, including future tree scratch representations. Result access SHALL remain available by stable handle. If support is unsupported, further native requests SHALL stop visibly until the owner explicitly changes policy or starts a new capability attempt.

#### Scenario: Replay and fork after compaction
- **WHEN** a compacted session is replayed, and separately forked at a turn retaining a completed compaction boundary, scratch and referenced results
- **THEN** after the replay surviving scratch is byte-equivalent, stored handles still resolve, and duplicate request/child identities retain their recorded outcomes without executing effects again; the fork retains the boundary and the surviving scratch and result handles, starts with an empty `meta/requests`, and neither re-executes recorded effects nor treats a new request as a duplicate solely because its id was used in the parent

#### Scenario: Unsupported policy stays explicit
- **WHEN** another step is requested with the same unsupported native policy
- **THEN** no request is sent and the user is told the unsupported reason and explicit recovery choices, not silently switched to off or local summary

#### Scenario: Mixed lineage history
- **WHEN** an older boundary matches the requested model but the latest surviving boundary is incompatible, or an opaque suffix item has a lineage mismatch other than a reasoning item recorded under another model of the same provider and route
- **THEN** no request is sent, an incompatible-continuity stop is visible, and the older matching boundary is not used as a fallback
