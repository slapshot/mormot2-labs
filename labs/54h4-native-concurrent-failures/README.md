# Lab Concurrent failure accounting (MT04)

CANDIDATE / NOT_RUN. FPC 3.2.5 Linux x86_64; official mORMot2 bf51968f4862d197727495dcf264783830fbb0d8, DEBUG/RTL/HeapTrc. No EP01 dependency. Use the dedicated expected-negative campaign; do not register in the positive-only test-native.sh manifest. TNegativeSuite extends TSynTestsLogged solely to expose failure entries; the existing lab.native.runner remains unchanged. External Bash oracle checks actual exit codes, diagnostics and memory reports. PASS of the campaign means a valid observation, not necessarily a correct framework outcome.

1/2/4/8 workers, 3 trials each; 1000 Check calls per worker, 4 uniquely named failures per worker. Independent worker completion counts and exact failure-entry multiset; record actual TestName even if empty. 45000 calls, 180 injected failures. A missing failure or false PASS is a finding, not a harness PASS claim.

Run: `bash scripts/lab54-negative-campaign.sh <official-checkout>`.
