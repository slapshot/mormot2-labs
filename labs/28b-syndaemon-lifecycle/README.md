# TSynDaemon lifecycle (Lab 28B)

Experimental characterization of the native mORMot2 daemon classes
(`TSynDaemon`, `TSynDaemonSettings`, `RunUntilSigTerminated`,
`SynDaemonIntercept`) at a pinned framework revision, following the
Template Method pattern: the framework owns the command line, the signal
interception, the wait loop and the settings persistence; the application
only implements `Start` and `Stop`.

Status: QUALIFIED 2026-12-24 at mORMot2 `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`,
FPC 3.2.5, Linux x86_64 — see the
[campaign evidence](../../docs/evidence/2026-12-24-lab-daemon-01a.md).
Native suite 48/48 assertions, black-box harness 7/7, HeapTrc clean on every
gate. Four framework findings recorded (F1–F4), no product or framework change.

[Italiano](README.it.md)

## Architecture

Small classes with explicit ownership; no daemon framework of our own.

| Unit | Responsibility |
|---|---|
| `lab.daemon.recorder.pas` | Ordered event recorder (`MARK` lines on stdout), the oracle for both native and black-box tests |
| `lab.daemon.runtime.pas` | Synthetic application runtime: ordered resource acquisition, fault injection, idempotent `Stop` |
| `lab.daemon.app.pas` | `TSynDaemon` adapter, settings classes, dedicated `TSynLog` subclass, log-spin worker thread |
| `main.pas` | Native suite (C01–C06) and process modes (`daemon`, `destroy-only`, `idle`, `logspin`) for the Python harness (C03, C07–C10) |

```mermaid
classDiagram
  class TSynDaemon {
    <<abstract, mORMot2>>
    +Start()* 
    +Stop()*
    +Command(cmd)
    +Destroy()
  }
  class TLabDaemon {
    -fRuntime: TSyntheticRuntime
    -fSpin: TLabLogSpinThread
    +Start()
    +Stop()
  }
  class TSynDaemonSettings {
    <<mORMot2>>
  }
  class TLabDaemonSettings {
    +RuntimeSlots: integer
  }
  class TLabDaemonSettingsProbe {
    +Destroy() records SETTINGS_DESTROYED
  }
  class TSyntheticRuntime {
    +Start(faultAfter)
    +Stop() idempotent
  }
  class TEventRecorder {
    +Mark(event)
    +Count(prefix)
  }
  TSynDaemon <|-- TLabDaemon
  TSynDaemonSettings <|-- TLabDaemonSettings
  TLabDaemonSettings <|-- TLabDaemonSettingsProbe
  TLabDaemon o-- TSyntheticRuntime : owns (created in Start, freed in Stop)
  TLabDaemon o-- TSynDaemonSettingsProbe : owned via both Create overloads
  TSyntheticRuntime ..> TEventRecorder : marks
  TLabDaemon ..> TEventRecorder : marks
```

Ownership: the daemon owns the settings instance for **both**
`TSynDaemon.Create` overloads (class overload allocates and loads it;
instance overload takes ownership of the supplied object) and owns the
runtime it creates in `Start`. `Destroy` (framework) calls
`fSettings.SaveIfNeeded`, then `Stop`, then frees the settings.

```mermaid
sequenceDiagram
  participant M as main (Command cRun)
  participant R as RunUntilSigTerminated
  participant K as kernel (signal)
  participant D as TLabDaemon
  M->>R: start=Start, stop=Stop, onlog=fLogClass.DoLog
  R->>R: SynDaemonIntercept(onlog) — SIGQUIT/TERM/INT/ABRT
  R->>D: Start
  D->>D: runtime acquires resources (MARK ACQUIRED i)
  loop main thread
    R->>R: while SynDaemonTerminated=0 do CheckSynchronize(100)  ⚠ F4 busy-spin
  end
  K-->>R: SIGTERM → DoShutDown handler
  Note over K: handler logs via DoLog ⚠ F1/F3 (not async-signal-safe),<br/>sets SynDaemonTerminated, wakes futex waiters
  R->>D: Stop (finally)
  D->>D: runtime releases in reverse order, freed
  R->>R: delete pid file (fork mode)
  M->>D: Free → Destroy
  D->>D: SaveIfNeeded + Stop again (no-op) + settings freed ⚠ C02
```

## Contracts (C01–C10)

| # | Contract | Verdict | Observed behavior at the pin |
|---|---|---|---|
| C01 | Ordinary startup | PASS | `Start` exactly once per run; framework wait loop; `Stop` once in the `finally` of `RunUntilSigTerminated` |
| C02 | Idempotent stop | PASS | `Stop` invoked **twice** per full lifecycle (run `finally` + `Destroy`); second call must be a no-op; distinct from real resource release (once) |
| C03 | Partial startup | PASS | Fault after k acquisitions: runtime releases exactly the k acquired, `Start` re-raises, `Stop` still called by `finally`, exit 1, no double free, HeapTrc clean |
| C04 | Destroy without Start | PASS | `Destroy` calls `Stop` unconditionally; `Stop` must tolerate the never-started state |
| C05 | Settings ownership | PASS | Both overloads transfer ownership; failing constructor (`EDaemon` on invalid work folder) raises **before** settings allocation and FPC still runs `Destroy` (observed: markers + HeapTrc clean) |
| C06 | Settings persistence | PASS | `LoadFromFile` (JSON), first `SaveIfNeeded` writes on `Destroy`, mutation round-trips, `fsoDisableSaveIfNeeded` keeps the file byte-identical, in-memory settings (`FileName=''`) never save |
| C07 | POSIX signals | PASS (characterized) | SIGTERM/SIGINT/SIGQUIT/SIGABRT all intercepted by `DoShutDown`; all four produce an orderly stop with **exit 0** — the framework does not distinguish them; only the `SynDaemonTerminated` value (15/2/3/6) and the log level (sllInfo vs sllExceptionOS) differ. Applications needing abort semantics must inspect the flag themselves (Lab 28 does) |
| C08 | Logging in the signal handler | Finding F1/F3 | See below |
| C09 | Foreground vs fork | PASS (characterized) + Finding F2 | `--fork`: parent exits 0 immediately (`fpExit`), child `fpSetSID` (session id == pid), `chdir('/')`, `fpUMask(0)` (observed `Umask: 0000`), pid file `.{name}{crc}.pid` in `RunUntilSigTerminatedPidFilePath`, stdio **not** detached (F2), `--state` exit = `ord(TServiceState)` (4 running / 1 stopped), double fork rejected exit 1 ("already forked"), `--kill` SIGTERM + pid file removal |
| C10 | Wait cost | Finding F4 | Main-thread wait `CheckSynchronize(100)` busy-spins when no synchronized event is pending: ≈2990 ms CPU per 3 s idle (≈100% of a core, ≈650M loop iterations/s, release build). `OsWaitOnValue` futex wait: 0.0 ms CPU. Stop latency is ms-level for both. RSS ≈6 MB, 1 thread, 3 fds (idle modes) |

### C08 — async-signal-safety of the handler logging path

`RunUntilSigTerminated` passes `fSettings.fLogClass.DoLog` to
`SynDaemonIntercept`; `DoShutDown` (the handler for SIGQUIT/TERM/INT/ABRT,
`SA_SIGINFO`) calls it **from signal context** before setting the flag.
`TSynLog.DoLog` allocates (FormatUtf8), takes `fWriteSafe`
(`TOSLightLock`, non-reentrant futex CAS, no owner tracking) and performs
buffered I/O — none of these are async-signal-safe. **STATIC_CONFIRMED** at
the pin ([posix.inc L5108–5145](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.os.posix.inc#L5108-L5145)).

Experimental results (isolated children, external timeout, ~180 signal
deliveries total):

- Deadlock/crash: **NOT_REPRODUCED** (0/~180). The fatal window (handler
  interrupts the very thread holding `fWriteSafe`, or the heap lock) is
  narrow; if hit, the non-reentrant lock makes the deadlock deterministic.
- Handler log line silently lost: **REPRODUCED** (finding F3) — 8/60 SIGTERM
  and 7/30 SIGQUIT trials of the single-threaded tight-logging loop lost the
  `SynDaemonIntercepted received SIG…` line despite the handler provably
  running (flag set, clean exit); 0/20 with the real multi-threaded
  `TSynDaemon`. Mechanism not fully identified (candidate: exception raised
  inside `DoLog` in signal context being swallowed across the signal frame).
- Control with nil callback (`Log=[]` → `fLogClass=nil`): always clean;
  note `Assigned()` on the bound class-method reference is still true, the
  no-op happens inside `DoLog` (`TSynLog.Add` guards `self=nil`).

Conclusion: the risk is real (static) and observable as log-line loss
(reproduced); a deadlock remains possible but was not reproduced in this
campaign. Do not treat a `TSynDaemon` stop-log line as guaranteed evidence.

### Findings

| ID | Where | Summary | Status |
|---|---|---|---|
| F1 | framework (test infra) | At the pin, a failing `TSynTestCase.Check` under a plain `TSynTests` runner raises `EAccessViolation` instead of reporting the failure (`TSynTests.DoLog(sllFail)` → `DebuggerNotify` → `TSynLog.Add=nil` when the class family was never created). Mitigated in `labs/support/lab.native.runner.pas` by touching `TSynLog.Family`; verified by isolated repro + gdb backtrace | REPRODUCED, mitigated in lab infra |
| F2 | framework | `CleanAfterFork` does not detach fd1/fd2: `Close(input/output/stderr)` is ineffective on the never-used FPC textrecs in the child and stderr is never reopened, so the forked daemon keeps the inherited stdout/stderr (a caller capturing the pipe blocks until the daemon exits). fd0, `chdir('/')`, `fpSetSID`, `fpUMask(0)` behave as documented | REPRODUCED |
| F3 | framework | In-handler `DoLog` line silently lost (~13% SIGTERM, ~23% SIGQUIT of single-thread tight-loop trials); see C08 | REPRODUCED |
| F4 | framework | `RunUntilSigTerminated` main-thread wait busy-spins (`CheckSynchronize(100)` returns immediately with an empty queue): an idle foreground `TSynDaemon` consumes ≈100% of one core; the futex path (`OsWaitOnValue`, used for non-main threads and by Lab 28) is free | REPRODUCED |

No mORMot2 source was modified; no upstream issue filed (out of scope).

## Reproduce

```bash
export MORMOT_DIR=/path/to/mORMot2   # at 18b2c462…, clean tree
bash scripts/qualify-lab-daemon-01a.sh
```

The script builds both profiles, runs the native suites of Lab 28 and 28B
with HeapTrc gates, the Lab 28 signal/drain harness and the Lab 28B
black-box harness, then checks for residual processes. Raw logs stay under
`build/` (private); aggregate results are recorded in the evidence file.

## Limits

- Single host (Arch-based Omarchy, kernel 7.3.6), FPC 3.2.5 x86_64, dynamic
  SQLite; no Delphi/Windows claim (the Windows service branch was not
  exercised).
- C08 deadlock is a narrow-window race: absence in ~180 trials is not
  absence in general; C10 figures are medians of 3 samples per mode on an
  otherwise idle host, not a benchmark.
- `TSystemD`, `TSynAngelize`, watchdog, packaging and real systemd units are
  out of scope (Lab 28C/28D candidates).

## Source references (pin 18b2c462)

- `src/app/mormot.app.daemon.pas` — `TSynDaemon` (Create overloads L303–330,
  Destroy L332–339, Command POSIX branch L632–656)
- `src/core/mormot.core.os.posix.inc` — `DoShutDown` L5108–5145,
  `SynDaemonIntercept` L5147–5171, `RunUntilSigTerminatedPidFile` L5279–5308,
  `RunUntilSigTerminated` L5381–5448, `CleanAfterFork` L5360–5379
- `src/core/mormot.core.os.pas` — `TOSLightLock` (futex, non-reentrant)
  L12301–12332, `SynDaemonTerminated` L6333
- `src/core/mormot.core.log.pas` — `TSynLog.DoLog` L6534–6549,
  `TSynLog.Add` L5530+ (nil guard), `DebuggerNotify` L6671–6681
- `src/core/mormot.core.fmt.pas` — `TSynJsonFileSettings.LoadFromFile`,
  `SaveIfNeeded` L7877+
- `src/core/mormot.core.test.pas` — `Check` L855–866, `TestFailed` L1242+,
  `TSynTests.DoLog` L1487–1501 (F1)
- Official example: `ex/tdd-service/AuditTrailServer.dpr`
