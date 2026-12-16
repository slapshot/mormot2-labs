# C4-04A.0 — Reporting replay qualification

Date: 16 December 2026. Status: PASS (operator-supplied foreground output, reviewed; no new benchmark execution).

Runner commit e01a6c0a5c9aac6bbd8e6abb8a4dddd19687bd5c. Original archive SHA-256 495204e58d6386b018e945ba73067345791c1bf5940ee9157cffc526d6f5f2e7 checked before and after replay. Corrected summarizer SHA-256 66125679e59a7c215a923c58811ad0f1132520f7f64cdd485f7ec0600b69649c; regression test SHA-256 6e859f60ee881f85e0853c93fc681f9e51055247ddb2de7ff59c41b1acb73280.
Three parser tests passed. 450 processes validated; 24 matched blocks per cardinality; all 450 complete VmHWM values match raw logs, all timing TSV rows unchanged; EXIT=0. RSS at 100k C4-02B vs original +12.828%, paired IQR +12.460% to +13.105%; all 24 pairs higher. All other reported changes reproduced. Original archive remains unchanged. Raw evidence retained locally; no new measurements or framework edits. Next C4-04A.1 phase instrumentation.
