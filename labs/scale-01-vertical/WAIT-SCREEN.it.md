# SCALE-01D3B — Notifiche watermark DURABLE

Stato: CANDIDATO / NON ESEGUITO. [Contratto completo](WAIT-SCREEN.md).

Confronto polling 1 ms (default) e TEvent FPC manual-reset privato per attesa, registrato sotto il gate del watermark. Il chiamante possiede evento/registrazione; il buffer conserva riferimenti borrowed, rimossi sotto gate prima della distruzione. Nessun reset condiviso; conferme parziali segnalano solo le sequenze eleggibili, fallimento tutte. Close ferma ammissioni ma lascia completare quelle già accettate. Solo il predicato protetto autorizza ACK dopo commit. Deadline monotona 5 s; verifica finale del predicato prima del timeout in entrambe le policy (piccola variazione al confine del controllo polling). Timeout non dimostra rollback. Nuova metrica click_waiting (solo registrazioni event); zero dopo drain. Misuriamo anche costo allocazione evento e scansione lista. Notificare non libera gli slot callback HTTP.

`python3 scripts/qualify-scale-01.py --profile wait-screen --client-threads 2`

Tre build, native/HeapTrc, wire base, nuove prove multi-waiter/close/failure/timeout/lifetime; quattro finestre crash controllate event RTL/SERVER con oracle SQLite. Otto celle DURABLE RTL a pool32 fisso, 64/256 connessioni, poll/event, due ripetizioni con ordine invertito. 50k RESIDENT l1, critical, coda4096, WAL/FULL, batch128/5ms, 10s warmup/20s misura; oracle D2 aggregato. Nessun cambio SQL/ACK/batching; nessuna decisione produttiva o capacità sostenibile qualificata. Archivi SCALE-01D3B-wait-screen-* in build/evidence. D3C/D3D/D4/D5 aperti.


Eseguito: [evidenza verificata](../../docs/evidence/2026-12-14-scale-01d3b.it.md). PASS funzionale locale, capacità non qualificata. POLL resta default.
