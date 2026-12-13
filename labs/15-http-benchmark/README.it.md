# Lab 15 — Prestazioni HTTP

Il benchmark usa il controller e il reader sintetico del Lab 13. Confronta `THttpServer` e `THttpAsyncServer` con 1, 2, 4 e 8 worker secondo le CPU disponibili. Ogni trasporto esegue lo stesso carico keep-alive con RTL e con l'allocatore server predefinito `fpcx64mm` di mORMot. Gli oracle dei Lab 13 e 14 verificano gli input rifiutati e il contratto delle risposte sintetiche.

Dalla radice del repository, con `MORMOT_DIR` impostato a un checkout ufficiale pulito e `FPC_BIN` a FPC 3.2.5, si possono eseguire entrambi i lab con uno dei due profili.

```bash
python3 scripts/benchmark-http.py --lab both --profile smoke
python3 scripts/benchmark-http.py --lab both --profile full
```

Usare `--lab 15` per eseguire questo solo laboratorio. Il runner compila entrambi i profili release, usa 16 connessioni di default e salva CSV, JSON e log privati in `build/evidence`. Client e server condividono l'host loopback, quindi i risultati descrivono questo carico a ciclo chiuso.

[Metodo e verifica dei sorgenti](../../docs/research/HTTP-BASE-01.it.md) · [Risultati misurati](../../docs/evidence/2026-12-13-http-base-01.it.md) · [Avanzamento](PROGRESS.md) · [Specifica](SPEC.md) · [English](README.md)
