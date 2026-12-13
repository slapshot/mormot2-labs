# Lab 16 — Opzioni server HTTP

Il runner condiviso usa il trasporto async del Lab 13 con numero fisso di worker. Per ogni allocatore confronta la baseline con `hsoHeadersInterning`, `hsoThreadSmooting`, `hsoThreadCpuAffinity` e `hsoNoStats`, una opzione alla volta. Payload e numero di connessioni restano fissi. Il runner verifica stato e corpo HTTP e campiona il numero effettivo di thread e le relative maschere di affinità.

Dalla radice del repository, indicare un checkout ufficiale pulito con `MORMOT_DIR` e FPC 3.2.5 con `FPC_BIN`.

```bash
python3 scripts/benchmark-http.py --lab both --profile smoke
python3 scripts/benchmark-http.py --lab both --profile full
```

Usare `--lab 16` per eseguire il solo confronto delle opzioni. Lo screening seleziona un'opzione per allocatore da ripetere insieme alla sua baseline. Le differenze misurate valgono per la fixture loopback e per il client a ciclo chiuso.

[Metodo e verifica dei sorgenti](../../docs/research/HTTP-BASE-01.it.md) · [Risultati misurati](../../docs/evidence/2026-12-13-http-base-01.it.md) · [Avanzamento](PROGRESS.md) · [Specifica](SPEC.md) · [English](README.md)
