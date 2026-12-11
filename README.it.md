# mORMot2 Labs

Laboratori pratici di Object Pascal e mORMot2: OOP, algoritmi, strutture dati, concorrenza, persistenza, applicazioni web native e benchmark riproducibili.

[English](README.md) · [Indice](labs/README.it.md) · [Roadmap](docs/ROADMAP.it.md) · [Stato migrazione](docs/MIGRATION.it.md)

## Stato

Repository autonomo: 61 programmi Pascal, 52 suite native registrate e oracoli esterni migrati. Il gate automatizzato completo del 9 dicembre 2026 è passato su Arch/Omarchy, con 109 test esterni. Restano da completare la parità degli harness e dei benchmark storici.

Linux x86_64, FPC 3.2.5, checkout ufficiale mORMot2 senza pin obbligatorio. Impostare `MORMOT_DIR` sul checkout pulito con gli oggetti statici non SQLite richiesti e `FPC_BIN` se necessario. `LAB_MORMOT_SHA` consente di imporre una revisione registrata. SQLite dinamico predefinito (`LAB_SQLITE_MODE=dynamic`), statico esplicito per riprodurre le prove storiche con oggetti compatibili. Nessuna GitHub Action. Suite interne native, debug con HeapTrc; Python per oracoli esterni, orchestrazione build/benchmark e report. Inglese primario, italiano secondario nello stesso repository.

Codice sperimentale, fixture sintetiche, loopback e DB temporanei. Non pubblicare credenziali, log grezzi, dati reali o sorgenti esterni senza licenza. Licenza generale da formalizzare prima di concedere diritti di riuso.

## Evidenze e libro

[Prima qualificazione](docs/evidence/2026-12-06-standalone.it.md) · [Progetto editoriale e capitolo campione](docs/book/README.it.md). Le etichette candidate/NOT RUN delle schede storiche descrivono lo stato di importazione; prevalgono le evidenze riferite al commit verificato.

[Gate 02: 67 test esterni superati](docs/evidence/2026-12-06-gate02.it.md). Risultato storico, superato nello scope dal gate del 9 dicembre.

## Compilazione parallela

Dalla radice del repository, dopo aver esportato MORMOT_DIR e FPC_BIN:

```bash
python3 scripts/benchmark-build.py --jobs 4 --color always
LAB_SKIP_BUILD=1 bash scripts/test-native.sh
LAB_SKIP_BUILD=1 bash scripts/test-external.sh
```

[Evidenze upstream e timing](docs/evidence/2026-12-09-upstream.it.md): 61 programmi, 417,55 s in sequenziale contro 65,27 s a 12 processi (6,40x). Quattro processi sono la scelta prudenziale quotidiana sulla macchina misurata. Il runner ricompila integralmente, non incrementalmente; non sovrapporre altre build/test. Vedi evidenze per limiti termici e confronto. [Caso di studio del libro](docs/book/it/06-01-parallel-builds.md).

## Campagna RESTMEMORY (Lab 53)

[Audit e piano](docs/RESTMEMORY.it.md): quattro nuovi programmi/suite candidati, NON ESEGUITI; le statistiche storiche sopra restano riferite alla qualifica precedente.
