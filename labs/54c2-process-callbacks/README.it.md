# Lab 54C2 — Eccezioni nei callback di processo

CANDIDATE / NOT_RUN. [English e locator](README.md).

Probe EP-01: il worker di TExternalProcess marca EOF nel finally anche in caso di eccezione del callback; WaitFor restituisce lo status del figlio. Verificare se il chiamante riceve 0 nonostante output incompleto. Non assumere che sia un bug: verificare contratto e confronto tra pin.

Il figlio emette FIRST, attende ACK, emette SECOND e scrive un marker DONE indipendente dal pump. Il callback invia ACK e, nel caso negativo, solleva un'eccezione sintetica. Nessun Sleep, assertion solo sul chiamante, campi dell'observer letti dopo join tramite Free. Controllo positivo: valore Boolean del callback ignorato e output non duplicato nel buffer interno.

CallbackControl: 8 assertion; CallbackExceptionProbe: 5. Totale 13. Il log EP01_RESULT distingue ZERO_WITH_TRUNCATED_OUTPUT, REPORTED_EXCEPTION, NONZERO_OR_TIMEOUT, FULL_OUTPUT e UNEXPECTED. PASS certifica il probe, non rende accettabile un eventuale output troncato. Un timeout non prova da solo che l'eccezione sia stata propagata. Conservare log e revisione effettiva.

Gate: due metodi, 13 assertion, HeapTrc zero, exit 0, evidenze raccolte. Callback bloccanti, processi figli, teardown e budget output rinviati al 54C3. Nessun codice prodotto modificato.

```bash
bash scripts/lab54-evidence.sh run 54c2-process-callbacks
```
