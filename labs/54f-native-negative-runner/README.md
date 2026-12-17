# Lab Negative runner contracts (54F)

CANDIDATE / NOT_RUN. FPC 3.2.5 Linux x86_64; official mORMot2 bf51968f4862d197727495dcf264783830fbb0d8, DEBUG/RTL/HeapTrc. No EP01 dependency. Use the dedicated expected-negative campaign; do not register in the positive-only test-native.sh manifest. TNegativeSuite extends TSynTestsLogged solely to expose failure entries; the existing lab.native.runner remains unchanged. External Bash oracle checks actual exit codes, diagnostics and memory reports. PASS of the campaign means a valid observation, not necessarily a correct framework outcome.

Nine isolated modes: positive, false, body exception, zero checks, MethodSetup exception, MethodCleanUp exception, unmatched restriction, pool wait timeout with release and join, external watchdog. Record actual lifecycle counters. External timeout must exit 124; no HeapTrc claim on forced termination.

Run: `bash scripts/lab54-negative-campaign.sh <official-checkout>`.
