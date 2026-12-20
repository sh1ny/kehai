## MODIFIED Requirements

### Requirement: Immutable full-result bytes
Accepted result bytes SHALL be stored whole in an immutable, content-addressed file in the session directory. Bytes are written as they arrive, and the store does not request the next producer chunk until the previous one is written. The file is complete and flushed before any record references it. No component other than the projection composer may cut, drop or rewrite result bytes, except that an RPC `result` reply MAY cut one overlong line to its encoded limit, marked `cut: true`, without changing the stored file.

#### Scenario: Large result stored whole
- **WHEN** a 50 MiB (52,428,800-byte), 1,000,000-line byte stream is delivered in 64 KiB chunks and stored as a result
- **THEN** the stored file is byte-identical to the input, its descriptor reports 52,428,800 bytes and 1,000,000 lines, the write is reported complete, and at no point has the producer delivered a chunk before the previous chunk was written

#### Scenario: Producer fails after emitting output
- **WHEN** the producer's byte stream delivers 10,000 bytes and then errors
- **THEN** the store finalizes the 10,000 persisted bytes under their content address and returns its descriptor, reported incomplete, together with the producer error, so the caller can record the call as `partial` or `error` with `complete: false` on its own result reference and page the accepted bytes through the handle

#### Scenario: Storage fails during write
- **WHEN** a disk write, flush or rename fails partway
- **THEN** the store returns a storage error stating the bytes accepted so far and the temporary file path, returns no descriptor, leaves no file under a final content-addressed name, and stops reading the producer

#### Scenario: Overlong line cut for an RPC read
- **WHEN** a stored result's first line is 200 KiB and the client reads it with `result`
- **THEN** the reply holds a cut prefix with `cut: true`, the stored file is byte-identical afterwards, and the model-facing composition and `read_more` of that result return what they returned before
