# Stato migrazione

Snapshot candidato: tutti i 57 eseguibili storici e relativi sorgenti/asset sono presenti; aggiunti i 3 nuovi laboratori 41–43. La unit systemd del Lab 28 è stata rinominata con nome neutro. I Lab 15, 16 e 22 riutilizzano altri programmi: le descrizioni sono presenti, i driver di benchmark storici non sono ancora portati.

- 51 suite native registrate.
- 9 programmi di integrazione esterna: 06-http-routing, 14-multiclient, 17-http-streaming, 29b3-log-crash, 33-tls, 34-websocket-async, 36-openapi, 39-postgresql, mvc-native-http.
- Oracoli esterni: Lab 30 e 31 qualificati (9 metodi); ulteriori 58 metodi candidati per Lab 06, 12–14, 17, 23–23F, 38 e 40. Totale 67 metodi registrati, da eseguire sul nuovo snapshot. Node >=22.6 richiesto per Lab 14; nessuna installazione automatica. Restano gli altri harness di rete, processo, TLS, generazione, benchmark e verifica di parità.
- Documentazione bilingue sintetica; le lezioni e le evidenze storiche complete non sono pubblicate. Nessun log grezzo o storia Git privata importati.
- Qualifica storica: 60 build, 51 suite, 18.926 asserzioni e 9 test esterni PASS alla revisione indicata nell'[evidenza](evidence/2026-12-06-standalone.it.md). Le aggiunte successive sono candidate.
- Licenza generale da formalizzare prima di concedere diritti di riuso.

Comandi locali predisposti (da eseguire dopo review del candidato):

```bash
bash scripts/build-all.sh
LAB_SKIP_BUILD=1 bash scripts/test-native.sh
LAB_SKIP_BUILD=1 bash scripts/test-external.sh
```

Il terzo comando esegue gli oracoli già migrati, non tutti i test esterni storici. Non pubblicare build/, log o dump.

## Benchmark ripristinati

I runner Lab 17, 23, 23B, 23C, 23C2, 23D, 23E, 23F e stress Lab 14 si aggiungono ai runner 30 e 31. Sono candidati, non eseguiti. Le misure release richiedono checkout pulito, toolchain pinned, directory build locale e oracoli verificati. Non pubblicare metadata grezzi. 

## Volume tecnico

[Indice e capitolo campione](book/README.it.md). Solo materiale editoriale selezionato, senza dettagli di infrastruttura o evidenze private. La versione integrale rimane separata.
