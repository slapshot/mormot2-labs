# Lab 30 — Strutture dati

Confronto TDynArray, IList e liste RTL; array hash e dizionari; record, oggetti e Identity Map con owner unico; validazione UTF-8. Modalità: dyn-list, generic-list, rtl-list, hashed, hashed-grow, dictionary, rtl-dictionary, records, objects, identity, unicode. Fixture sintetiche. I due probe Find non dimostrano il percorso binario: vedere Lab 41 e 42. Risultati borrowed validi solo durante il lifetime dell'owner. Nessuna concorrenza o eviction.

Build: `bash scripts/build-labs.sh 30-data-collections`. Stato: sorgente storico revisionato e importato; qualifica runtime autonoma da eseguire.

[English](README.md)
