# C4-04A.1 smoke — initial failure and R1

Initial archive RESTMEMORY-C4-04A1-SMOKE-MOTyjRsq.tar.xz, SHA-256 a50848b229cceb5d33687f48fd342f0baba2e57c148f5fa57f39c843920c8553 independently checked against supplied checksum. Exit 1. Clean build passed; all 13 clean probes reported 427 assertions, zero failures. Instrumented release compilation stopped at storage line 3309: comment split by conditional insertion, leaving "was verified" as code. No profile timings collected.

R1 framework commit f235492eb144d52b1a9a1a51bddfa007e90c9d7d: restores complete comment and places probe before pointer reset. Disabled instrumentation source matches baseline line-by-line after removing diagnostic conditionals, empty lines and indentation; all standalone diagnostic closing directives reviewed. No algorithm change.

Runner commit 96655b3985ff73a14f658dadc285bd4220ae544b, SHA-256 ed2eda058cf14b343c3f5ae61a66318ebe4234089154c50b7e4e23e8b49201b4, blob 541c6efad648e0dd65020d6f0e65d5682633a893. Independently reconstructed from supplied archive, bash -n and both embedded Python blocks compile successfully; published Git blob matches locally checked bytes. Only framework pin changed. R1 runtime and compilation pending. Initial evidence and frozen baseline preserved.
