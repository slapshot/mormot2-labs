# mORMot2 Labs

Laboratori pratici di Object Pascal e mORMot2: OOP, algoritmi, strutture dati, concorrenza, persistenza, applicazioni web native e benchmark riproducibili.

[English](README.md) · [Indice](labs/README.it.md) · [Roadmap](docs/ROADMAP.it.md) · [Stato migrazione](docs/MIGRATION.it.md)

## Stato

Snapshot candidato standalone: 60 programmi Pascal, 51 suite native registrate, 9 programmi di integrazione esterna e tre descrizioni di benchmark. Sorgenti e asset storici migrati; parità completa di test esterni e benchmark ancora pendente. Prima qualifica standalone superata a una revisione precisa; le modifiche successive richiedono un nuovo gate.

Linux x86_64, FPC 3.2.5, mORMot2 2.4.18232 al commit `ead6470c0c4abba78c11ca8bc157e5cfee804972`. Impostare `MORMOT_DIR` sul checkout upstream con dipendenze statiche richieste e `FPC_BIN` se necessario. Nessuna GitHub Action. Suite interne native, debug con HeapTrc; Python solo per oracoli esterni e benchmark. Inglese primario, italiano secondario nello stesso repository.

Codice sperimentale, fixture sintetiche, loopback e DB temporanei. Non pubblicare credenziali, log grezzi, dati reali o sorgenti esterni senza licenza. Licenza generale da formalizzare prima di concedere diritti di riuso.

## Evidenze e libro

[Prima qualificazione](docs/evidence/2026-12-06-standalone.it.md) · [Progetto editoriale e capitolo campione](docs/book/README.it.md). Le etichette candidate/NOT RUN delle schede storiche descrivono lo stato di importazione; prevalgono le evidenze riferite al commit verificato.

[Gate 02: 67 test esterni superati](docs/evidence/2026-12-06-gate02.it.md). Le 41 nuove verifiche esterne sono ancora candidate.
