# SCALE-01D5E — Generatore LAN separato e telemetria I/O server

Stato: ESEGUITO / NESSUN RATE REMOTO QUALIFICATO. Segue il protocollo storico. È la qualificazione con generatore separato successiva al D5 locale. Non ripete D4B né le campagne native/HeapTrc/SERVER/crash.

## Topologia e perimetro

- Server: workstation Omarchy con FPC 3.2.5, pin mORMot2 e SQLite dinamica 3.54.1 alt1 già qualificati. Possiede catalogo RESIDENT da 1M e database click DURABLE.
- Client: seconda macchina/VM Linux sulla stessa LAN privata. Esegue soltanto il generatore asyncio standard library; non apre né ispeziona i database server.
- Il server si lega a un singolo IPv4 LAN esplicito, passato come ultimo argomento opzionale a `serve`. Tutte le invocazioni storiche continuano a usare `127.0.0.1`. Il launcher non usa bind wildcard.
- HTTP è senza autenticazione e TLS. Usare esclusivamente LAN privata fidata, fixture sintetica, porta dedicata e regola firewall limitata al singolo client. Mai port-forward, WAN, Internet o produzione.
- Misura capacità end-to-end con generatore separato e include la latenza LAN. Non è il limite puro loopback, una misura isolata di fsync o una qualifica WAN.

## Workload e gate

Una build release RTL, catalogo RESIDENT 1M Zipf1, candidato TRWLightLock, 4 worker async, un listener, risposte DURABLE deferred, SQLite WAL/FULL, attesa watermark POLL, capacità analytics bounded 4096. Client: 64 connessioni persistenti, coda 256, pacing assoluto intended-start, niente pipelining HTTP, budget 25ms pre-invio, timeout 6s. Verifica esatta Location e ID per ogni 302; campionamento remoto di `/metrics` ogni 500ms. Ogni ID osservato è salvato in TSV per riconciliazione SQL offline.

Rampa 2k/4k/6k/8k req/s, warmup 5s + misurazione 10s per rate, stop al primo rate misurato fallito. Se fallisce 2k, un solo fallback rampa a 1k. Il rate più alto superato diventa candidato. Tre ripetizioni misurate con warmup prima di ciascuna; fail-fast al primo errore. Se ripetizioni o soak falliscono, un solo tentativo a metà rate (minimo 250 req/s). Soak soltanto dopo tre ripetizioni positive.

Profilo breve: warmup 5s, ripetizioni 20s, soak 60s. `--full`: warmup 15s, ripetizioni 60s, soak 600s. Usare `--full` per il tentativo di qualificazione definitiva.

## Telemetria server

`scale_01_d5e_monitor.py` campiona ogni 500ms il processo server: tick CPU, VmRSS/VmHWM/VmSize, thread, byte letti/scritti dal processo e `/proc/diskstats` dei dispositivi Linux. Il client campiona backlog e contatori applicativi tramite `/metrics` remoto. Serve a distinguere saturazione scheduler/coda client da pressione sul processo server e sullo storage. Diskstats sono contatori di sistema del dispositivo, non un timer fsync isolato per SQLite.

## Esecuzione

Sulla workstation server, dopo pull pulito di `feature/lab-scale-01-02`:

```bash
export SCALE_D5E_CLIENT_IP=<IPv4-LAN-privato-del-client>
bash scripts/run_scale_01_d5e_server.sh
```

Il launcher verifica toolchain e Source ID esatto SQLite 3.54.1 alt1, compila una sola build release RTL, crea fixture DB proprietarie sotto `build/evidence`, si lega soltanto all'indirizzo LAN selezionato dalla route sulla TCP 18080 e attende lo shutdown graceful. Eseguirlo in tmux. Se UFW è attivo, consentire TCP 18080 soltanto dall'indirizzo client. Non disabilitare il firewall.

Copiare sul client solo i due file Python (non servono checkout del repository o installazioni SQLite):

```bash
ssh <utente>@<ip-client> 'mkdir -p ~/scale-01-d5e'
scp scripts/scale_01_rate.py scripts/scale_01_d5e_client.py \
  <utente>@<ip-client>:~/scale-01-d5e/
```

Sul client (Python >=3.11), usare l'IP server stampato dal launcher:

```bash
python3 -m py_compile ~/scale-01-d5e/scale_01_rate.py \
  ~/scale-01-d5e/scale_01_d5e_client.py
OUT="$HOME/scale-01-d5e/run-$(date -u +%Y%m%dT%H%M%SZ)"
python3 ~/scale-01-d5e/scale_01_d5e_client.py \
  --host <IPv4-LAN-server> --port 18080 --full --output "$OUT"
```

Terminato il client, premere Enter nel terminale server per lo shutdown graceful. Copiare l'archivio client `.tar.xz` e il sidecar `.sha256` nella directory server stampata, quindi eseguire:

```bash
python3 scripts/verify_scale_01_d5e.py \
  --server-dir <directory-run-server-stampata> \
  --client-archive <directory-run-server>/<nome-archivio-client>.tar.xz
```

Il verificatore controlla integrità di entrambi i database, stato canonico catalogo 1M, sequenza/journal click, riconciliazione esatta ID osservato-payload, contatori finali server e checksum archivio client. Produce archivio combinato e SHA256. Telemetria e archivi grezzi restano locali in `build/evidence` ignorata da Git; non committarli.

## Interpretazione

- Un PASS full qualifica soltanto il rate testato su questa LAN a due host e con questa toolchain.
- Un PASS breve è screening; la qualifica full resta aperta.
- Persistenza PASS con capacità FAIL significa integrità/ACK verificati, ma nessun rate sostenibile qualificato.
- Un drop pre-invio/scheduler client non è un HTTP 503 e non va attribuito all'admission server.
- Nessun cambio di allocator/lock/default produttivo è autorizzato da questo esperimento. Critical resta il default prodotto; RW è solo candidato di screening.

## Orchestrazione remota in un solo comando

Il launcher può eseguire l'intera sequenza usando la configurazione/agent SSH già presenti. Impostare IPv4 privato del client e utente SSH, quindi avviare il launcher su Omarchy server:

```bash
export SCALE_D5E_CLIENT_IP=<IPv4-LAN-privato-client>
export SCALE_D5E_CLIENT_USER=<utente-SSH>
export SCALE_D5E_AUTO_CLIENT=1
bash scripts/run_scale_01_d5e_server.sh
```

La modalità automatica verifica Python remoto >=3.11, copia i due script client, avvia il server, esegue da remoto la campagna D5E completa, recupera archivio/checksum client, arresta il server in modo graceful e avvia il verificatore indipendente. Registra il codice di uscita client; anche un FAIL di capacità conserva e verifica le evidenze. L'identità SSH proviene da agent/configurazione locale; nessuna chiave o credenziale è conservata nel repository. Se la modalità automatica è assente o zero, il launcher attende il client eseguito manualmente e poi Enter per lo shutdown graceful.


## Primo tentativo remoto del 2026-12-14 — preflight di connettività fallito

La prima esecuzione D5E completa ha compilato e avviato correttamente il server su `<server-private-LAN-IPv4>:18080`; i controlli locali health/readiness sono passati. Il client Debian `<client-private-LAN-IPv4>` è poi andato in timeout prima di qualsiasi fase di carico. I contatori server sono rimasti a zero richieste, zero click accettati e zero righe journal. Entrambi i controlli SQLite di integrità sono passati e il catalogo da un milione di righe è canonico. Questo **non è un risultato di capacità** e non qualifica la persistenza DURABLE sotto carico. Le evidenze indicano il percorso TCP/HTTP client-server (firewall host, ACL di rete o route), ma non identificano quale controllo abbia bloccato la connessione.

Prima di ripetere la campagna completa, verificare che TCP `18080` da `<client-private-LAN-IPv4>` a `<server-private-LAN-IPv4>` sia consentito sulla LAN privata di laboratorio. Se UFW è attivo sul server, aggiungere soltanto questa regola limitata all'IP sorgente:

```bash
sudo ufw allow from <client-private-LAN-IPv4> to any port 18080 proto tcp
sudo ufw status verbose
```

Il client ora registra la fase esatta del preflight e l'endpoint HTTP in caso di errore. Il verificatore distingue l'integrità strutturale del database dalla persistenza sotto carico: un database vuoto con zero eventi accettati non viene più dichiarato PASS di persistenza.

Campagna con generatore separato eseguita: [evidenze](../../docs/evidence/2026-12-14-scale-01d5e-remote.it.md). Nessun rate qualificato; mancano DB/log server, verifica HTTP e contatori remoti soltanto.
