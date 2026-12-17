# Lab 54C — Processi esterni nativi

CANDIDATE / NOT_RUN. [English e fonti](README.md).

TExternalProcess ufficiale, senza estensione aggiuntiva e senza Python. Fixture indipendenti: programmi Linux già installati, shell solo per una stringa sintetica fissa. Nessuna interpolazione di input non fidato. Tutte le assertion sul chiamante.

| Metodo | Assertion |
|---|---:|
| ExitAndSeparateStreams | 13 |
| LiteralArguments | 3 |
| BinaryStdin | 5 |
| TimeoutAndKill | 5 |
| InvalidExecutable | 4 |
| ChildWorkingDirectory | 4 |
| Totale | 34 |

Verifiche: codice uscita non zero, stdout/stderr separati, consumo buffer, avvio singolo, argomenti letterali (anche vuoti), 256 KiB binari con StdinContent, timeout senza terminazione, SIGKILL, fallimento avvio, isolamento cwd. Cat attende stdin per rendere il timeout deterministico. Nessuna asserzione concorrente nei callback. In 54C2/54C3: callback che sollevano eccezioni, attese e teardown, processi figli, terminazione graceful, budget output e confronto pin. Nessun bug dichiarato.

Gate: 6 metodi, 34 assertion, exit 0, HeapTrc zero e raccolta evidenze.

```bash
bash scripts/lab54-evidence.sh run 54c-native-external-process
```
