# Lab 54C3 — EP01-A3 isolamento callback stdout/stderr

Esecuzione A/B riportata dall'operatore; metadati del collector da acquisire. [English](README.md).

Stesso sorgente contro upstream ufficiale bf51968f e candidato cd41c08c; patch congelata. Il figlio sintetico scrive FIRST sullo stream selezionato, attende ACK, scrive SECOND sullo stesso stream e OTHER sull'altro, poi marker indipendente DONE ed exit 0. L'observer può sollevare un'eccezione solo dopo ACK. Nessuna assertion nei callback, nessuno Sleep arbitrario, lettura dello stato dopo join tramite distruzione del processo.

| Metodo | Assertion | Atteso |
|---|---:|---|
| StdoutControl | 11 | stdout FIRSTSECOND, stderr OTHER |
| StderrControl | 11 | stderr FIRSTSECOND, stdout OTHER |
| StdoutFailure | 9 | FIRST su stdout, profilo atteso |
| StderrFailure | 9 | FIRST su stderr, profilo atteso |

4 metodi, 40 assertion. In ogni caso: ACK, marker, stimolo verificato, exit figlio zero, buffer interni vuoti e nessuna nuova invocazione del callback fallito.

Con LAB_EP01_EXPECT=official si richiede wait=0, nessuna eccezione e stream opposto vuoto. Con candidate si richiede EExternalProcessCallback, messaggio con nome dello stream, stream opposto esattamente OTHER, exit figlio preservato. wait=-1 dopo eccezione è il valore iniziale, non un timeout. Il default characterize accetta uno dei due profili noti per direzione: non equivale al gate esplicito candidato. Conservare le due righe EP01_A3_RESULT, metadati e HeapTrc. Nessuna dichiarazione PASS prima della compilazione/esecuzione reale.

```bash
LAB_EP01_EXPECT=candidate bash scripts/lab54-evidence.sh run 54c3-process-stream-isolation
```

Limiti: output piccolo, un errore per processo; volume/drain, callback bloccanti e lifecycle non ancora qualificati (EP01-A4). Nessuna modifica ai prodotti o submission upstream.

[Evidenza A3](../../docs/evidence/lab54/54c3-process-stream-isolation/qualification.md): 40/40 per variante, HeapTrc PASS, stream opposto preservato dal candidato. Segue [54C4](../54c4-process-pipe-drain/README.it.md).
