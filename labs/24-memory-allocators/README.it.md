# Lab 24 — Carichi di memoria

[English](README.md) · [Protocollo di qualifica](REQUALIFICATION.md) · [Registro dei gate](PROGRESS.it.md)

La fixture esercita allocazione e refill di blocchi grezzi, oggetti trattenuti e a finestra, trasferimento di ownership tra producer e consumer e sostituzione ripetuta di un insieme vivo fisso. La suite nativa mORMot2 controlla checksum, contabilità, durata degli oggetti, distruzione cross-thread e svuotamento. Python gestisce i processi e verifica in modo indipendente i risultati emessi e il footprint su Linux.

## Esecuzione locale

Impostare `MORMOT_DIR` sul checkout ufficiale pulito di mORMot2 e `FPC_BIN` sul compilatore FPC 3.2.5 locale. Eseguire altri build, test e carichi al di fuori della campagna.

```bash
bash scripts/test-native.sh 24-memory-allocators
python3 scripts/benchmark-lab24.py --mode smoke --color always
python3 scripts/benchmark-lab24.py --mode full --color always
```

Il comando nativo usa RTL e HeapTrc. La CLI storica accetta ancora `raw 1024 4` e `objects 1024 64`. Ogni profilo release ha eseguibili e PPU separati. Smoke verifica lo stesso flusso su scala ridotta. Full esegue tre repliche delle 16 celle della matrice, più un trasferimento e una prova churn da 600 s per ciascuno dei profili RTL e SERVER. Entrambe le modalità scrivono log, mappe, risultati e un archivio privato con file SHA-256 sotto `build/evidence/`, anche in caso di fallimento gestito.

## Protocollo di misura

- Raw mantiene partizionamento, classi di dimensione, refill degli ID pari e verifica dei byte agli estremi. Gli oggetti possiedono un payload gestito di 64 byte e lo verificano interamente prima del rilascio. I conteggi riguardano i blocchi e gli oggetti espliciti della fixture. La prova di trasferimento conta i blocchi grezzi e registra separatamente la durata delle interfacce.
- Un solo batch di slot riutilizzabili limita il trasferimento. Il producer alloca blocco, stringa e interfaccia direttamente nello slot. Due eventi mORMot2 pubblicano il batch e confermano il rilascio. Il consumer valida e rilascia ogni payload. Entrambi i thread terminano prima che l'owner possa recuperare gli slot incompleti. Il distruttore dell'interfaccia registra il thread su cui viene eseguito.
- Il churn mantiene 4.096 blocchi grezzi vivi a ogni fine ciclo, sostituendoli uno per volta e alternando le classi di dimensione. La fixture registra i byte di payload richiesti e verifica i dati prima e dopo la sostituzione. Il processo padre campiona la memoria durante l'attività, dopo lo svuotamento e dopo un secondo di inattività.
- Le prove release usano lo stesso protocollo `/proc` dal processo padre, con barriere esplicite prima e dopo il carico. Il campionamento può perdere picchi brevi. L'HWM del kernel include l'avvio. Il PSS è facoltativo e i contatori dell'heap seguono la contabilità dell'allocatore in uso. Queste osservazioni caratterizzano il footprint della fixture. Da sole non determinano la frammentazione interna né l'assenza generale di leak.
- SERVER con `FPCMM_REPORTMEMORYLEAKS` usa un build separato e due sottoprocessi di controllo. Il controllo positivo lascia deliberatamente allocato un blocco sintetico da 37 byte. HeapTrc in debug e il report in finalizzazione dell'allocatore forniscono evidenze diagnostiche distinte.

Matrice e copertura storica della CLI provengono dalla campagna del Lab 24 del 25 novembre 2026. Il runner attuale riusa i carichi Pascal del Lab 24 e recupera le definizioni dei casi e le verifiche esterne all'interno di questo repository.
