# Stato migrazione

Snapshot candidato: tutti i 57 eseguibili storici e relativi sorgenti/asset sono presenti; aggiunti i 3 nuovi laboratori 41–43. La unit systemd del Lab 28 è stata rinominata con nome neutro. I Lab 15, 16 e 22 riutilizzano altri programmi: le descrizioni sono presenti, i driver di benchmark storici non sono ancora portati.

- 51 suite native registrate.
- 9 programmi di integrazione esterna: 06-http-routing, 14-multiclient, 17-http-streaming, 29b3-log-crash, 33-tls, 34-websocket-async, 36-openapi, 39-postgresql, mvc-native-http.
- Oracoli Python attualmente portati: Lab 30 e 31; gli altri harness di rete, processo, database, TLS, generazione e benchmark richiedono adattamento. La parità completa con la suite storica non è attestata.
- Documentazione bilingue sintetica; le lezioni e le evidenze storiche complete non sono pubblicate. Nessun log grezzo o storia Git privata importati.
- Qualifica: NON ESEGUITA. Nessuna asserzione o benchmark viene dichiarato PASS.
- Licenza generale da formalizzare prima di concedere diritti di riuso.

Comandi locali predisposti (da eseguire dopo review del candidato):

```bash
bash scripts/build-all.sh
LAB_SKIP_BUILD=1 bash scripts/test-native.sh
LAB_SKIP_BUILD=1 bash scripts/test-external.sh
```

Il terzo comando copre soltanto gli oracoli già migrati, non tutti i test esterni storici. Non pubblicare build/, log o dump.
