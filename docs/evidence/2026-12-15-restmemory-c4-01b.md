# RESTMEMORY-C4-01B — Native edge/lifecycle candidate

15 December 2026. **Implemented, NOT RUN.** C4-01A remains PASS; C4-01B is a bounded native comparison, not full framework qualification.

## Inputs and recovery

The operator recovered the historical C3-R1 runner. Supplied runner SHA-256 `fc1705447d27b0f557f268da8c25849d8d418464d24b767ed86c06b9b885c32d`; Bash syntax checked. The original C3-R1 archive has not been recovered, so identity to its archived runner is not independently established. The 21-assertion CleanTailAppendDelete probe is now preserved in Lab 53E. The three historical static dependency hashes in the supplied runner match the independently verified C4-01A provenance:
- sha512-x64sse4.o: `4286a0a1d3017f7f097d6e366cf0ff1e81e37d17581f09b416705a524f967592`
- crc32c64.o: `62c2df45f259811ad0bda3411d9f4c4740073cf89e3ab439455b5a8b0674bfb3`
- libdeflatepas.a: `195cc3c854a5abeb71be6b54247e31f7f48a102e758fd95f5f7aeb95548020e5`

Framework pins unchanged: C3 `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`, C4-01 `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`. Labs source candidate `594d6a380ba9034102ed0a6c87d2528f112b4c0b`. Native test source is public in [Lab 53E](../../labs/53e-restmemory-tracking/main.pas); the existing Lab 53E registration remains unchanged, and the explicit c3-edge/c4-edge dispatches are executed by this campaign runner.

## Run

Download [qualify-restmemory-c4-01b.sh](../../scripts/qualify-restmemory-c4-01b.sh) from the Labs branch, verify SHA-256 `bb7b8b72d078d0b9e958d90141b43fcbe1b3949d9b6a939437fd41dc14fbbdb7`, then run with Bash. Option `--preflight-only` checks the local toolchain/dependencies without cloning or compiling. It also writes an evidence archive. Without the option, isolated framework/Labs checkouts are fetched from GitHub; no historical local worktree, binary, or raw C3 archive needed. FPC launcher/compiler, actual dynamically loaded SQLite binary/source ID and three static objects must match the pinned hashes. Default static directory is the local mORMot2-upstream static/x86_64-linux; override with RESTMEMORY_STATIC_DIR. These dependency binaries are not vendored in Labs; a different workstation must supply matching bytes. See C4-01A for toolchain pins. No toolchain change or automatic replacement.

## Expected coverage

13 probes per profile and variant: the original 299 assertions, 21 historical edge assertions and 107 new assertions (six 11-assertion position/density cases, nine mixed-order, twelve reentrancy, twenty send-exception). Four builds, 52 runs, 1708 assertions, 26 debug HeapTrc reports expected. Reentrancy probes intentionally exercise synchronous capture/send callbacks, rejecting overlapping flush, snapshot resolution and reconfiguration. Timeout or failure is evidence, not a PASS; do not assume reentrancy works. No destruction of an object still in use. No new benchmark, no lock/write-cost instrumentation, no official full-suite test in this bounded gate. Bash and embedded Python syntax checked locally; Pascal compilation and execution pending. Review remaining lifecycle and official regression qualification before C4-02. No algorithm change, no upstream push, no dev/main merges, no public raw logs.
