# Lab Worker exception propagation (MT05)

CANDIDATE / NOT_RUN. FPC 3.2.5 Linux x86_64; official mORMot2 bf51968f4862d197727495dcf264783830fbb0d8, DEBUG/RTL/HeapTrc. No EP01 dependency. Use the dedicated expected-negative campaign; do not register in the positive-only test-native.sh manifest. TNegativeSuite extends TSynTestsLogged solely to expose failure entries; the existing lab.native.runner remains unchanged. External Bash oracle checks actual exit codes, diagnostics and memory reports. PASS of the campaign means a valid observation, not necessarily a correct framework outcome.

Seven isolated modes: inline/forced/pool raise, forced/pool caught and forced/pool Check(false). Explicit reached/finalized markers, caller-side reporting controls, actual exit and failure entries. Unhandled worker exceptions that leave exit 0 are classified as findings.

Run: `bash scripts/lab54-negative-campaign.sh <official-checkout>`.
