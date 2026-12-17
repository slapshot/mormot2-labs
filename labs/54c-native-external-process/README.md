# Lab 54C — Native external process

Status: CANDIDATE / NOT_RUN. [Italiano](README.it.md).

Qualify upstream TExternalProcess using independent Linux executable fixtures: /bin/sh (fixed synthetic command only), /usr/bin/printf, cat, pwd and true. No Python, no shell interpolation of untrusted data, no product binaries. Only the test suite is compiled here; the fixtures are existing OS programs. All assertions run on the calling thread. Explicit argv is used for every Start.

| Method | Expected assertions |
|---|---:|
| ExitAndSeparateStreams | 13 |
| LiteralArguments | 3 |
| BinaryStdin | 5 |
| TimeoutAndKill | 5 |
| InvalidExecutable | 4 |
| ChildWorkingDirectory | 4 |
| Total | 34 |

[Upstream class at bf51968f](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/src/core/mormot.core.os.pas#L6670-L6840) and [official tests](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/test/test.core.base.pas#L4331-L4675). Original contributor extension mormot.ext.os not required. StdinContent belongs to the pump; do not combine it with manual writes. WaitFor waits for process and output; -1 is not proof of termination. Buffers are consuming reads. One-shot lifecycle. No assumption of exact process-start timing. Outer runner timeout remains active; future adversarial tests require isolated watchdogs. Callback exceptions, blocking callbacks, child process cleanup, graceful termination, output budgets and pin comparison are deferred to 54C2/54C3. No upstream defect claim.

Gate: six methods, 34 assertions, zero failures, exit 0, HeapTrc zero, collector evidence. Run `bash scripts/lab54-evidence.sh run 54c-native-external-process`. Actual upstream revision must be recorded.
