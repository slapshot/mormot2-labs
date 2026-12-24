# Ciclo di vita di TSynDaemon (Lab 28B)

Caratterizzazione sperimentale delle classi native mORMot2 per daemon
(`TSynDaemon`, `TSynDaemonSettings`, `RunUntilSigTerminated`,
`SynDaemonIntercept`) a una revisione pinnata del framework, seguendo il
pattern Template Method: il framework possiede riga di comando,
intercettazione dei segnali, loop di attesa e persistenza dei settings;
l'applicazione implementa solo `Start` e `Stop`.

Stato: QUALIFICATO il 2026-12-24 a mORMot2 `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`,
FPC 3.2.5, Linux x86_64 — vedere
l'[evidenza della campagna](../../docs/evidence/2026-12-24-lab-daemon-01a.it.md).
Suite nativa 48/48 assertion, harness black-box 7/7, HeapTrc pulito a ogni
gate. Quattro finding sul framework registrati (F1–F4); nessuna modifica a
prodotti o framework.

[English](README.md)

## Architettura

Classi piccole con ownership esplicita; nessun framework proprietario per i
daemon.

| Unit | Responsabilità |
|---|---|
| `lab.daemon.recorder.pas` | Recorder ordinato di eventi (righe `MARK` su stdout), oracolo comune per test nativi e black-box |
| `lab.daemon.runtime.pas` | Runtime applicativo sintetico: acquisizione ordinata di risorse, fault injection, `Stop` idempotente |
| `lab.daemon.app.pas` | Adapter `TSynDaemon`, classi settings, sottoclasse `TSynLog` dedicata, thread worker di log-spin |
| `main.pas` | Suite nativa (C01–C06) e modalità processo (`daemon`, `destroy-only`, `idle`, `logspin`) per l'harness Python (C03, C07–C10) |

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
    +Destroy() registra SETTINGS_DESTROYED
  }
  class TSyntheticRuntime {
    +Start(faultAfter)
    +Stop() idempotente
  }
  class TEventRecorder {
    +Mark(event)
    +Count(prefix)
  }
  TSynDaemon <|-- TLabDaemon
  TSynDaemonSettings <|-- TLabDaemonSettings
  TLabDaemonSettings <|-- TLabDaemonSettingsProbe
  TLabDaemon o-- TSyntheticRuntime : possiede (creato in Start, liberato in Stop)
  TLabDaemon o-- TSynDaemonSettingsProbe : posseduto con entrambi gli overload Create
  TSyntheticRuntime ..> TEventRecorder : mark
  TLabDaemon ..> TEventRecorder : mark
```

Ownership: il daemon possiede l'istanza settings con **entrambi** gli
overload di `TSynDaemon.Create` (l'overload con classe la alloca e carica;
quello con istanza acquisisce la proprietà dell'oggetto fornito) e possiede
il runtime creato in `Start`. `Destroy` (framework) chiama
`fSettings.SaveIfNeeded`, poi `Stop`, poi libera i settings.

```mermaid
sequenceDiagram
  participant M as main (Command cRun)
  participant R as RunUntilSigTerminated
  participant K as kernel (segnale)
  participant D as TLabDaemon
  M->>R: start=Start, stop=Stop, onlog=fLogClass.DoLog
  R->>R: SynDaemonIntercept(onlog) — SIGQUIT/TERM/INT/ABRT
  R->>D: Start
  D->>D: il runtime acquisisce le risorse (MARK ACQUIRED i)
  loop thread principale
    R->>R: while SynDaemonTerminated=0 do CheckSynchronize(100)  ⚠ F4 busy-spin
  end
  K-->>R: SIGTERM → handler DoShutDown
  Note over K: l'handler logga via DoLog ⚠ F1/F3 (non async-signal-safe),<br/>imposta SynDaemonTerminated, risveglia i waiter futex
  R->>D: Stop (finally)
  D->>D: runtime rilascia in ordine inverso, freed
  R->>R: cancella il pid file (modalità fork)
  M->>D: Free → Destroy
  D->>D: SaveIfNeeded + di nuovo Stop (no-op) + settings liberati ⚠ C02
```

## Contratti (C01–C10)

| # | Contratto | Esito | Comportamento osservato al pin |
|---|---|---|---|
| C01 | Startup ordinario | PASS | `Start` esattamente una volta per run; loop di attesa del framework; `Stop` una volta nel `finally` di `RunUntilSigTerminated` |
| C02 | Stop idempotente | PASS | `Stop` invocato **due volte** per lifecycle completo (`finally` del run + `Destroy`); la seconda deve essere un no-op; distinto dal rilascio reale delle risorse (una volta) |
| C03 | Startup parziale | PASS | Fault dopo k acquisizioni: il runtime rilascia esattamente le k acquisite, `Start` ri-solleva, `Stop` comunque chiamato dal `finally`, exit 1, nessun double free, HeapTrc pulito |
| C04 | Distruzione senza Start | PASS | `Destroy` chiama `Stop` incondizionatamente; `Stop` deve tollerare lo stato mai-avviato |
| C05 | Ownership dei settings | PASS | Entrambi gli overload trasferiscono la proprietà; costruttore fallito (`EDaemon` su work folder non valida) solleva **prima** dell'allocazione dei settings e FPC esegue comunque `Destroy` (osservato: marker + HeapTrc pulito) |
| C06 | Persistenza dei settings | PASS | `LoadFromFile` (JSON), la prima `SaveIfNeeded` scrive in `Destroy`, la mutazione fa round-trip, `fsoDisableSaveIfNeeded` lascia il file byte-identico, settings in-memory (`FileName=''`) mai salvati |
| C07 | Segnali POSIX | PASS (caratterizzato) | SIGTERM/SIGINT/SIGQUIT/SIGABRT intercettati da `DoShutDown`; tutti e quattro producono un arresto ordinato con **exit 0** — il framework non li distingue; differiscono solo il valore di `SynDaemonTerminated` (15/2/3/6) e il livello di log (sllInfo vs sllExceptionOS). Un'applicazione che necessita di semantiche abort deve ispezionare il flag (come fa il Lab 28) |
| C08 | Logging nel signal handler | Finding F1/F3 | Vedi sotto |
| C09 | Foreground vs fork | PASS (caratterizzato) + Finding F2 | `--fork`: il padre esce subito con 0 (`fpExit`), il figlio `fpSetSID` (session id == pid), `chdir('/')`, `fpUMask(0)` (osservato `Umask: 0000`), pid file `.{name}{crc}.pid` in `RunUntilSigTerminatedPidFilePath`, stdio **non** staccato (F2), `--state` exit = `ord(TServiceState)` (4 running / 1 stopped), doppio fork rifiutato con exit 1 ("already forked"), `--kill` SIGTERM + rimozione pid file |
| C10 | Costo dell'attesa | Finding F4 | L'attesa sul thread principale `CheckSynchronize(100)` va in busy-spin quando non ci sono eventi sincronizzati in coda: ≈2990 ms di CPU per 3 s di idle (≈100% di un core, ≈650M iterazioni/s, build release). Atesa futex `OsWaitOnValue`: 0,0 ms. Latenza di arresto nell'ordine dei ms per entrambe. RSS ≈6 MB, 1 thread, 3 fd (modalità idle) |

### C08 — async-signal-safety del percorso di logging nell'handler

`RunUntilSigTerminated` passa `fSettings.fLogClass.DoLog` a
`SynDaemonIntercept`; `DoShutDown` (handler per SIGQUIT/TERM/INT/ABRT,
`SA_SIGINFO`) lo chiama **dal contesto del segnale** prima di impostare il
flag. `TSynLog.DoLog` alloca (FormatUtf8), acquisisce `fWriteSafe`
(`TOSLightLock`, futex CAS non rientrante, senza owner tracking) ed esegue
I/O bufferizzato — nessuna di queste operazioni è async-signal-safe.
**STATIC_CONFIRMED** al pin
([posix.inc L5108–5145](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.os.posix.inc#L5108-L5145)).

Risultati sperimentali (figli isolati, timeout esterno, ~180 consegne di
segnale in totale):

- Deadlock/crash: **NOT_REPRODUCED** (0/~180). La finestra fatale (l'handler
  interrompe proprio il thread che possiede `fWriteSafe`, o il lock
  dell'heap) è stretta; se colpita, il lock non rientrante rende il deadlock
  deterministico.
- Riga di log dell'handler persa silenziosamente: **REPRODUCED** (finding
  F3) — 8/60 trial SIGTERM e 7/30 SIGQUIT del loop single-thread di logging
  intenso hanno perso la riga `SynDaemonIntercepted received SIG…` pur con
  handler sicuramente eseguito (flag impostato, uscita pulita); 0/20 con il
  `TSynDaemon` reale multi-thread. Meccanismo non completamente identificato
  (candidato: eccezione sollevata dentro `DoLog` in contesto di segnale e
  assorbita attraverso il signal frame).
- Controllo con callback nil (`Log=[]` → `fLogClass=nil`): sempre pulito;
  notare che `Assigned()` sul riferimento a class method legato resta true,
  il no-op avviene dentro `DoLog` (`TSynLog.Add` guarda `self=nil`).

Conclusione: il rischio è reale (statico) e osservabile come perdita di
righe di log (riprodotto); un deadlock resta possibile ma non è stato
riprodotto in questa campagna. Non trattare una riga di log di stop di
`TSynDaemon` come prova garantita.

### Finding

| ID | Dove | Sintesi | Stato |
|---|---|---|---|
| F1 | framework (infra di test) | Al pin, un `TSynTestCase.Check` fallito sotto un runner `TSynTests` semplice solleva `EAccessViolation` invece di registrare il fallimento (`TSynTests.DoLog(sllFail)` → `DebuggerNotify` → `TSynLog.Add=nil` quando la famiglia della classe non è mai stata creata). Mitigato in `labs/support/lab.native.runner.pas` toccando `TSynLog.Family`; verificato con repro isolato + backtrace gdb | REPRODUCED, mitigato nell'infra dei lab |
| F2 | framework | `CleanAfterFork` non stacca fd1/fd2: `Close(input/output/stderr)` è inefficace sui textrec FPC mai usati nel figlio e stderr non viene mai riaperto, quindi il daemon forkato conserva stdout/stderr ereditati (un chiamante che cattura la pipe resta bloccato finché il daemon non esce). fd0, `chdir('/')`, `fpSetSID`, `fpUMask(0)` si comportano come documentato | REPRODUCED |
| F3 | framework | Riga di log dell'handler persa silenziosamente (~13% SIGTERM, ~23% SIGQUIT dei trial single-thread a loop intenso); vedere C08 | REPRODUCED |
| F4 | framework | L'attesa sul thread principale di `RunUntilSigTerminated` va in busy-spin (`CheckSynchronize(100)` ritorna subito con coda vuota): un `TSynDaemon` foreground idle consuma ≈100% di un core; il percorso futex (`OsWaitOnValue`, usato per thread non principali e dal Lab 28) è gratuito | REPRODUCED |

Nessuna modifica al sorgente mORMot2; nessuna issue upstream aperta (fuori
scope).

## Riproduzione

```bash
export MORMOT_DIR=/path/to/mORMot2   # a 18b2c462…, tree pulito
bash scripts/qualify-lab-daemon-01a.sh
```

Lo script compila entrambi i profili, esegue le suite native di Lab 28 e 28B
con i gate HeapTrc, l'harness segnali/drain del Lab 28 e l'harness black-box
del Lab 28B, poi verifica l'assenza di processi residui. I log grezzi
restano sotto `build/` (privati); i risultati aggregati sono registrati nel
file di evidenza.

## Limiti

- Host singolo (Omarchy su base Arch, kernel 7.3.6), FPC 3.2.5 x86_64,
  SQLite dinamica; nessuna affermazione su Delphi/Windows (il ramo Windows
  service non è stato esercitato).
- Il deadlock C08 è una race a finestra stretta: l'assenza in ~180 trial non
  è assenza in generale; le cifre C10 sono mediane di 3 campioni per modalità
  su host altrimenti idle, non un benchmark.
- `TSystemD`, `TSynAngelize`, watchdog, packaging e unit systemd reali sono
  fuori scope (candidati Lab 28C/28D).

## Riferimenti al sorgente (pin 18b2c462)

- `src/app/mormot.app.daemon.pas` — `TSynDaemon` (overload Create L303–330,
  Destroy L332–339, ramo POSIX di Command L632–656)
- `src/core/mormot.core.os.posix.inc` — `DoShutDown` L5108–5145,
  `SynDaemonIntercept` L5147–5171, `RunUntilSigTerminatedPidFile` L5279–5308,
  `RunUntilSigTerminated` L5381–5448, `CleanAfterFork` L5360–5379
- `src/core/mormot.core.os.pas` — `TOSLightLock` (futex, non rientrante)
  L12301–12332, `SynDaemonTerminated` L6333
- `src/core/mormot.core.log.pas` — `TSynLog.DoLog` L6534–6549,
  `TSynLog.Add` L5530+ (guardia nil), `DebuggerNotify` L6671–6681
- `src/core/mormot.core.fmt.pas` — `TSynJsonFileSettings.LoadFromFile`,
  `SaveIfNeeded` L7877+
- `src/core/mormot.core.test.pas` — `Check` L855–866, `TestFailed` L1242+,
  `TSynTests.DoLog` L1487–1501 (F1)
- Esempio ufficiale: `ex/tdd-service/AuditTrailServer.dpr`
