# Lab 54 — Evidence / Evidenze

Public, reviewed aggregate reports only. Raw logs and archives stay under ignored build/evidence/lab54. No hostnames, usernames, absolute local paths, private product data or secrets in tracked reports. Do not equate reported execution with an independently reproduced result.

| Lab | Report | Scope |
|---|---|---|
| 54A | [Qualification](54a-native-test-fixtures/qualification.md) | 3 methods, 11 assertions |
| 54B | [Qualification](54b-native-filesystem/qualification.md) | 4 methods, 20 assertions |

| 54B2 | [Qualification](54b2-bounded-file-read/qualification.md) | 4 methods, 22 assertions |

| 54C | [Qualification](54c-native-external-process/qualification.md) | 6 methods, 34 assertions |

| 54C2 | [Characterization](54c2-process-callbacks/qualification.md) | 2 methods, 13 assertions; EP-01 reproduced once |

## Collection

From repository root, with MORMOT_DIR set:

    bash scripts/lab54-evidence.sh run 54b-native-filesystem
    bash scripts/lab54-evidence.sh archive private
    bash scripts/lab54-evidence.sh archive public

The run command forces a fresh debug build and preserves full console, test, ANSI (if enabled), HeapTrc, revision/dirty-state and binary hash evidence, plus a public-summary.md candidate. It invokes the existing runner, never substitutes the gate. Review the candidate and copy it into the corresponding tracked lab directory under a unique filename before committing. Do not copy raw logs. Preserve failures, too. No automatic git commit or upload. Do not overlap other builds. Archives are generated on demand; review private archives before sharing. SHA-256 verifies archive integrity, not test correctness. Exact archive bytes may depend on file contents, modes and tar/xz versions.

Italiano: nel repository conserviamo solo report sintetici revisionati. Le evidenze integrali rimangono in build/evidence, escluso da Git. Il comando run produce una proposta di report da revisionare e versionare; archive genera tar.xz e checksum SHA-256, senza push automatici.

Archive location convention: all generated Lab 54 campaign .tar.xz and .sha256 files are placed directly in build/evidence/; raw run directories remain in build/evidence/lab54/. No HOME output. For checksum verification, cd build/evidence and run sha256sum -c on the matching .sha256 file. Existing archives are not moved automatically.
