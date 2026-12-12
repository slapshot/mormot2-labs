# R7D2 — field mask and compiler profile isolation (NOT RUN)

AB only, exact restored revision. Four builds -O1/-O2 crossed with -gh absent/present, all other explicit options identical, no -g/-gl. Existing R7D1 debug builds had both debug flags, so a change here may require separate debug-flag experiments. Execute original flush-observe 1000 workload plus native mask-diagnostic suite. Byte oracle on the synthetic two-field record, expected raw Amount mask 02 followed by zeros; JSON FillFrom with pre-poisoned output masks, set intersection, explicitly supplied mask through TRestBatch.Update and serialization (no destination send), resident dirty state after explicit Amount-only ORM Update, then exact SQL verification. 84 assertions expected if all pass; actual outcomes unknown. Four parallel builds, eight sequential runtime processes, all attempted after successful builds. A failure at an earlier stage is informative, not proof of compiler defect. No framework instrumentation, no patch, no timing claims. Raw logs remain private. Runtime pending.

## Runtime result — 2026-12-12 — FAIL (diagnostic complete)

Archive SHA256 independently matched `876c410d209b514abd1c87442a6c6d39ac0234a5c725e8a36f828939b59f82e3`. Labs `431d3ccc960c6346ba1d1debb2d3bdefaa7c9ca4`; AB 37b28c0a2f88a062ae572f0d40a5e4ce1740cf91, reference ABC1 09a975734603a54ec7379bd2933c5eb38db562f0. FPC 3.2.5, executable SHA256 1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b; SQLite 3.54.1 alt1 and exact library hash/source IDs in all eight runs. Four builds wall 10 s, exit 1; four HeapTrc reports zero unfreed blocks.

| Profile | Full workload | Parse/intersection | Explicit batch | Resident tracking |
|---|---|---:|---:|---:|
| O1 no gh | FAIL | 30/30 | 21/21 | 22/33 |
| O1 gh | PASS | 30/30 | 21/21 | 22/33 |
| O2 no gh | FAIL | 30/30 | 21/21 | 21/33 |
| O2 gh | FAIL | 30/30 | 21/21 | 21/33 |

290/336 assertions pass. Explicit Amount-only ORM updates leave all ten resident masks zero on O1, nonzero incorrect bytes on O2; SQL payload stale in all four mask probes. O1 mask probe flush reports success without work. Full workload without explicit field selection passes only O1+gh. Parser/intersection and explicit batch encoding controls pass across profiles. Root narrowed to resident dirty tracking path, not proven compiler defect. Suspect inline InternalTrackChangeUpdated's 64-bit pointer reinterpretation of const Fields; R7D3 compares native set union and independent removal of inline. No production pin change.
