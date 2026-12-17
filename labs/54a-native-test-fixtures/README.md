# Lab 54A — Native test fixtures

Status: CANDIDATE / NOT_RUN. [Italiano](README.it.md) · [Research roadmap](../../docs/research/lab-54-native-testing.md).

A synthetic bounded counter demonstrates contract-derived checks rather than computing expected values from the candidate. A positive capacity is required, the initial value is zero, a successful increment adds exactly one, rejection leaves state unchanged. This is a serial, in-process test; no files, network or product dependencies.

| Published method | Expected assertions |
|---|---:|
| StartsEmpty | 3 |
| RejectsAtLimit | 6 |
| RejectsInvalidCapacity | 2 |
| Total | 11 |

Fixture allocated in MethodSetup and released in MethodCleanUp, with idempotent CleanUp fallback. CheckNot checks the negated condition; do not interpret its Boolean return as a success flag. CheckRaised at the reviewed revision checks the exact exception class when supplied. Existing RunNativeSuite verifies Run and nonzero assertion count, and both failure counters.

Build and test with existing infrastructure:
```bash
bash scripts/test-native.sh 54a-native-test-fixtures
```

Acceptance: all three methods executed, NATIVE_RESULT assertions=11 failed=0 cases_failed=0, exit 0, HeapTrc zero. Review the method log and exact counter separately from the generic script. Record actual mORMot2 SHA, compiler and flags. No test result claimed yet. This does not replace any Agent Python test by itself.
