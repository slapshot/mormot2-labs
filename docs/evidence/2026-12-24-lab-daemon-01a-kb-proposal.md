# Proposta di aggiornamento KB — LAB-DAEMON-01A (solo proposta, KB non modificata)

Data: 2026-12-24. Pin verificato: mORMot2 `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`,
FPC 3.2.5, Linux x86_64. KB di riferimento: `dfda5f9` (branch `dev`).
Evidenza: [campagna](2026-12-24-lab-daemon-01a.it.md). La Knowledge Base non è
stata modificata da questo incarico; questa scheda è la proposta per il
proprietario della KB.

## 1. `mormot2-mapping/system-services/daemon.md`

### 1.1 Correzione: il signal handler NON è privo di allocazioni quando il callback di log è registrato

La scheda afferma oggi, per `DoShutDown`: «nessuna allocazione di memoria
nell'handler». Vero solo per la mappatura segnale→testo (`TShort7`, commentata
"code below has no memory allocation"). Quando `SynDaemonInterceptLog` è
assegnato — ed è il caso standard di `TSynDaemon.Command(cRun/cFork)`, che passa
`fSettings.fLogClass.DoLog` a `RunUntilSigTerminated` →
`SynDaemonIntercept(onlog)` — l'handler chiama `TSynLog.DoLog` **dal contesto
del segnale**: formattazione con allocazione (`FormatUtf8`), lock
`fWriteSafe` (`TOSLightLock`, futex CAS **non rientrante**, senza owner
tracking, [os.pas L12301+]), I/O bufferizzato. Nessuna di queste operazioni è
async-signal-safe. Testo proposto in sostituzione:

> L'handler scrive il numero del segnale in `SynDaemonTerminated` e risveglia
> i waiter via `OsWakeAllOnValue` (futex su Linux). La mappatura
> segnale→testo non alloca (`TShort7`), ma se un callback `TSynLogProc` è
> registrato — `TSynDaemon.Command(cRun/cFork)` passa sempre
> `fSettings.fLogClass.DoLog` — l'handler invoca `TSynLog.DoLog` dal contesto
> del segnale: allocazioni, lock non rientrante `fWriteSafe` e I/O
> bufferizzato, nessuna delle quali async-signal-safe. Con `Log=[]`
> (`fLogClass=nil`) la reference legata resta `Assigned` ma `TSynLog.Add`
> guarda `self=nil` e il callback è un no-op: l'unico percorso privo di
> rischio è il logging disabilitato.

Evidenza sperimentale Lab 28B (18b2c462, ~180 consegne di segnale, figli
isolati con timeout esterno):

- Deadlock/crash: NOT_REPRODUCED (0/~180); la finestra fatale (handler
  interrompe il thread che possiede `fWriteSafe` o il lock dell'heap) è
  stretta ma, se colpita, il lock non rientrante rende il deadlock
  deterministico (STATIC_CONFIRMED nel sorgente).
- Perdita silenziosa della riga di log dell'handler: REPRODUCED — 8/60 trial
  SIGTERM e 7/30 SIGQUIT con loop di logging single-thread (riga
  `SynDaemonIntercepted received SIG…` assente pur con handler eseguito:
  flag impostato, uscita pulita, nessun placeholder di errore); 0/20 con
  `TSynDaemon` reale multi-thread. Meccanismo non identificato con certezza
  (candidato: eccezione in `DoLog` in contesto di segnale assorbita
  attraverso il signal frame).
- Lezione operativa: non trattare la riga di log di stop come prova
  garantita; per audit di shutdown usare marker applicativi fuori dal
  logger (es. righe `MARK` del Lab 28B o file marker).

### 1.2 Aggiunta: busy-spin dell'attesa sul thread principale (F4)

`RunUntilSigTerminated` sul thread principale usa
`while SynDaemonTerminated=0 do CheckSynchronize(100)`: con coda di
sincronizzazione vuota `CheckSynchronize` ritorna immediatamente e il loop
consuma ≈100% di un core (misurato: ≈2990 ms CPU su 3 s idle, ≈650M
iterazioni/s, release -O2; il percorso `OsWaitOnValue`/futex dei thread non
principali misura 0,0 ms). Proposta di aggiunta alla sezione POSIX:

> Un `TSynDaemon` foreground (`--run`) idle consuma un core intero: il ramo
> main-thread di `RunUntilSigTerminated` esegue `CheckSynchronize(100)` in
> busy-spin (misurato al pin 18b2c462). Il ramo futex (`OsWaitOnValue`,
> thread non principale) è gratuito. Applicazioni sensibili al consumo
> idle devono attendere con `OsWaitOnValue(@SynDaemonTerminated,…)` in un
> proprio loop (pattern Lab 28) invece di `Command(cRun)`, oppure accettare
> il costo e dimensionare la unit systemd di conseguenza.

### 1.3 Aggiunta: `CleanAfterFork` non stacca fd1/fd2 (F2)

Nella sezione fork: `fpUMask(0)`, `chdir('/')` e `fpSetSID` verificati
sperimentalmente (Umask 0000, cwd=/, session id==pid). Tuttavia
`Close(input/output/stderr)` è inefficace sui textrec FPC mai usati nel
processo padre e `stderr` non viene mai riaperto: il figlio forkato conserva
i descrittori stdout/stderr ereditati (osservato: fd1/fd2 puntano ancora
alla pipe/file del chiamante; fd0 `/dev/null` è ambiguo perché già tale
dallo spawn). Conseguenza: un chiamante che cattura stdout con una pipe
(`subprocess.PIPE`, backtick shell) resta bloccato fino all'uscita del
daemon. Proposta:

> `CleanAfterFork` non garantisce il distacco di fd1/fd2 quando i textrec
> standard non sono mai stati usati prima del fork: il daemon forkato può
> conservare la pipe del chiamante aperta. I caller di `--fork` non devono
> bloccarsi su pipe ereditate; usare redirect su file o `O_CLOEXEC` a monte.
> `fpUMask(0)` implica che ogni file creato dal daemon forkato nasce con
> permessi 0666/0777 (meno il mode del create): rilevante per pid file e log.

### 1.4 Aggiunta: caratterizzazione segnali ed exit code (C07)

SIGTERM/SIGINT/SIGQUIT/SIGABRT sono tutti intercettati e producono arresto
ordinato con exit 0; `TSynDaemon` non distingue segnali "gentili" da abort:
solo il valore di `SynDaemonTerminated` (15/2/3/6) e il livello di log
(sllInfo per TERM, sllExceptionOS per QUIT/ABRT) differiscono. Un servizio
che deve propagare semantiche di abort al supervisore (es. `Restart=on-failure`)
deve ispezionare il flag e impostare `ExitCode` (pattern Lab 28: `Require`
sul segnale atteso → exit 1 su SIGABRT). `--state` esce con
`ord(TServiceState)` (4=running, 1=stopped).

## 2. `mormot2-mapping/testing/native-qualification.md`

### 2.1 Nuova trappola: `Check(false)` diventa EAccessViolation senza runner logged (F1)

Al pin 18b2c462, con `TSynTests` semplice (senza `TSynTestsLogged` e senza
famiglia `TSynLog` inizializzata), la prima assertion fallita non viene
registrata: `TSynTests.DoLog(sllFail)` → `TSynLogTestLog.DebuggerNotify` →
`TSynLog.Add` restituisce nil (famiglia della classe mai creata:
`PrivateSlot=nil`, «FamilyCreate should have been called») →
`LogInternalText` su istanza nil → SIGSEGV (backtrace gdb:
`LOCKANDPREPAREWRITE this=0x0`, log.pas L5814). Sintomi: caso interrotto da
`! Raised EAccessViolation`, `AssertionsFailed=0`, `FailedCount≥1`, messaggio
di fallimento perduto. Mitigazione verificata (isolated repro): toccare
`TSynLog.Family` prima di `Suite.Run` nel runner (adottata in
`labs/support/lab.native.runner.pas`); le suite che passano restano
invariate (nessuna istanza di log creata senza fallimenti). Proposta di riga
per il registro dei rischi della scheda:

| ID | Simbolo | Osservazione | Stato |
|---|---|---|---|
| NT-03 | TSynTests.DoLog(sllFail) / TSynLog.Add | Assertion fallita → EAccessViolation se la famiglia TSynLog non è mai stata creata; messaggio perduto, AssertionsFailed resta 0 | REPRODUCED al pin 18b2c462 (gdb backtrace), mitigato nel runner Labs |

Nota: la trappola maschera il messaggio, non produce falsi PASS (Good=False,
exit 1), ma degrada la diagnosi e rende ogni failure un «crash» del caso.

## 3. Riferimenti puntuali (pin 18b2c462)

- `src/core/mormot.core.os.posix.inc`: `DoShutDown` L5108–5145,
  `SynDaemonIntercept` L5147–5171, `RunUntilSigTerminatedPidFile` L5279–5308,
  `RunUntilSigTerminatedForKill` L5318–5367, `CleanAfterFork` L5360–5379,
  `RunUntilSigTerminated` L5381–5448
- `src/core/mormot.core.os.pas`: `TOSLightLock.LockSpin/Lock` L12301–12332,
  `SynDaemonTerminated` L6333, `INFINITE` L2722
- `src/core/mormot.core.log.pas`: `TSynLog.DoLog` L6534–6549, `TSynLog.Add`
  L5530+ (guardia `self=nil`, uscita `lf=nil`), `DebuggerNotify` L6671–6681
- `src/core/mormot.core.test.pas`: `Check` L855–866, `TestFailed` L1242+,
  `TSynTests.DoLog` L1487–1501
- `src/app/mormot.app.daemon.pas`: overload `Create` L303–330, `Destroy`
  L332–339, ramo POSIX `Command` L632–656
- Lab: `labs/28b-syndaemon-lifecycle/` (README con contratti C01–C10),
  evidenza campagna `docs/evidence/2026-12-24-lab-daemon-01a.it.md`
