# Lab 54B2 — Bounded file read

CANDIDATE / NOT_RUN. Linux x86_64 synthetic descriptor probes; not a production private-file reader. [Italiano](README.it.md).

| Method | Expected assertions |
|---|---:|
| ExactAndShortRead | 7 |
| SizeIsNotEof | 6 |
| DescriptorIdentity | 5 |
| NoFollowAndNonBlocking | 4 |
| Total | 22 |

At upstream bf51968f4862d197727495dcf264783830fbb0d8, [FileReadAll](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/src/core/mormot.core.os.pas#L8464-L8485) loops until requested length or error/EOF; false may leave a partially changed buffer. [FileSize(handle)](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/src/core/mormot.core.os.posix.inc#L2046-L2054) uses fstat and cannot guarantee later size or EOF. No complete private-file policy found in the reviewed helpers or flydev extension catalog. Use POSIX for final-component no-follow and nonblocking open plus descriptor type checks; no reads from FIFO. The deterministic append is not a concurrency stress test. No guarantee about ancestor path resolution, concurrent in-place writes, access control or production security. Existing product code remains private and unchanged.

Gate: all four methods, exactly 22 assertions, zero failures, exit 0, HeapTrc zero, no fixture directories. Run `bash scripts/lab54-evidence.sh run 54b2-bounded-file-read`. Retain raw local evidence. No defect claim: verify documented semantics before adoption.
