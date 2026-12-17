# Lab 54H1 — Conteggio assertion concorrenti (MT01)

CANDIDATE / NOT_RUN. Baseline ufficiale congelata, nessuna dipendenza EP01. Un worker, aggregazione dal chiamante con 8 worker, poi 2/4/8 worker su istanza condivisa per tre prove. 100000 iterazioni per worker, contatori indipendenti e oracolo aritmetico dopo join. 11 record, 4.300.000 Check diretti previsti. Il gate di caratterizzazione accetta conteggio esatto o perdita positiva nei test concorrenti; il controllo singolo deve essere esatto. LAB_MT01_STRICT=1 impone esattezza. Tempo rilascio/join diagnostico. Attribuzione fallimenti ed eccezioni separate.

Prima campagna: [evidenza MT01](../../docs/evidence/lab54/mt01-initial-campaign/qualification.md). 9/9 prove concorrenti con incrementi persi; controllo singolo e aggregazione dal chiamante PASS. Caratterizzazione verificata, esattezza del contatore non soddisfatta. Nessuna conclusione sul contatore dei fallimenti.

MT01 riprodotto in 18/18 prove multiworker; perdita aggregata 74,16%. Esattezza concorrente non soddisfatta. [Complete campaign / Campagna completa](../../docs/evidence/lab54/mt-complete-campaign/qualification.md).
