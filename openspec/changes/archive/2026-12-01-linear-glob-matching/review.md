## Round 3: all 3 Required Changes are applied

I checked each one against the edited files and `search.dart`.

| # | Required Change | Status | Evidence |
|---|---|---|---|
| 1 | Per-chunk cancel check in the D3 Choice and the Decision summary | Applied | `design.md:62` adds D3 item 3. It covers both loops, cites the right lines and includes `run.kill()` for direct mode. `design.md:63` adds rejection (c). The D3 row at `design.md:83` now says "check `context.cancel` per chunk in `_runRg`". The citations match the source: `rewriter.add` is at `search.dart:671` and `:764`, and the existing `isClosed` checks are at `:673` and `:766`, so those ranges are right. |
| 2 | Cancellation wording and residual per-call cost | Applied | The required wording is at `design.md:132` (Resource Bounds) and `design.md:137` (Flow & State Gaps). There is a new Risks / Trade-offs bullet at `design.md:164`. The timeout column now covers the rewrite loops. The proposal's Impact line (`proposal.md:28`) also mentions the cancel check, which is consistent. |
| 3 | A step ceiling a test can assert | Applied | The THEN at `spec.md:18` now has the exact `4 * expandedChars * path.length` ceiling, and D4 rule (3) at `design.md:70` cites the same ceiling. |

The suggestions were also applied cleanly:
- **S2:** `design.md:46` says the O(1) raw-length check applies to every glob and uses the expanded-length message.
- **S3:** `[{]x{a,b}` is listed at `design.md:140` and as the fourth deliberate change at `design.md:165`, which says it is covered by a unit test.
- **S4:** `design.md:142` says `\/` acts as a separator and anchors the glob, and a trailing `\` is a literal.
- **S5:** `proposal.md:28` now names `SearchLineRewriter._accept`.

**One formatting nit (doesn't block):** the new Resource Bounds row at `design.md:132` has unescaped pipes in `<= 4096 * |path|`. Pipes inside backticks still split table cells in GitHub-flavoured Markdown, so that row will render with extra columns. Row 131 already escapes them as `\|path\|`, and row 132 should do the same. The Mechanism Ledger row at `design.md:154` has the same problem from round 2. The prose copies at lines 137 and 164 are fine. The meaning is correct either way.

VERDICT: APPROVE_WITH_CHANGES
CHANGES_APPLIED: yes

I only read files and did not write anything. To record this, update `review.md` as follows:
- Set `CHANGES_APPLIED: no` to `yes`.
- Add a Rebuttals entry saying R1–R3 and S2–S5 were fixed, citing the lines above.

Let the Specwright tooling regenerate the progress block and footer.

<!-- specwright-design-progress -->
<!-- eyJ2ZXJzaW9uIjoxLCJyb3VuZCI6Mywic2NvcGVfcm91bmQiOjMsImV4dGVuZGVkIjpmYWxzZSwibG9nIjpbeyJyb3VuZCI6MiwicmVwYWlycyI6IkFkZHJlc3NlZCBDMSAodGlnaHRlciAyNTYvNDA5Ni8xNiBjYXBzIGluY2wgYnJhY2UtZnJlZSwgTyhzdW18cF9pfCp8cGF0aHwpIGJvdW5kLCAxMHgvMTAweCByb3dzLCBTZWFyY2hMaW5lUmV3cml0ZXIgMS1lbnRyeSBtZW1vKSwgTTEgKGRyb3BwZWQgcGFja2FnZTptZXRhKSwgTTIgKGlubGluZWQgdGVzdCBydWxlcyksIE0zIChhc3NlcnRhYmxlIFRIRU5zIGFuZCBleGFjdCBlcnJvciBtZXNzYWdlcyksIFMxLVMzLiJ9LHsicm91bmQiOjMsInJlcGFpcnMiOiJBcHBsaWVkIGFsbCAzIFJlcXVpcmVkIENoYW5nZXMgZnJvbSByb3VuZCAyIChEMy4zIHBlci1jaHVuayBjYW5jZWwgY2hlY2ssIFJlc291cmNlIEJvdW5kcy9GbG93L1Jpc2tzIHJlc2lkdWFsIGNvc3Qgd29yZGluZywgYXNzZXJ0YWJsZSA0KmV4cGFuZGVkQ2hhcnMqcGF0aC5sZW5ndGggc3RlcCBjZWlsaW5nKSBwbHVzIFMyLVM1LiJ9XX0= -->

## Review progress

- Validated round: 3 (scope round 3)
- Repairs before round 2: "Addressed C1 (tighter 256/4096/16 caps incl brace-free, O(sum|p_i|*|path|) bound, 10x/100x rows, SearchLineRewriter 1-entry memo), M1 (dropped package:meta), M2 (inlined test rules), M3 (assertable THENs and exact error messages), S1-S3."
- Repairs before round 3: "Applied all 3 Required Changes from round 2 (D3.3 per-chunk cancel check, Resource Bounds/Flow/Risks residual cost wording, assertable 4*expandedChars*path.length step ceiling) plus S2-S5."
