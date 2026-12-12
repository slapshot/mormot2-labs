# RESTMEMORY-01G-R5C — Qualificazione batch di sole cancellazioni rifiutato

[Provenienza, SHA256 e dati completi](./2026-12-12-restmemory-01g-r5c.md).

Gate exit 0. 34 asserzioni, quattro esiti conformi, quattro heap trace senza blocchi non liberati. Controllo ordinario 11/11 per variante; probe di errore 3/6 originale, 6/6 Patch B. Due build parallele in 10 s.

Fault injection nativa: override EngineBatchSend restituisce 503 prima di SQL, logging disattivato. Originale: success=1, raised=0, calls=0, operations=0, target_rows=1. Patch B: success=0, raised=0, calls=1, operations=1, target_rows=1. La patch completa raggiunge il ramo di errore e restituisce False senza eccezione. Non dimostra isolatamente la necessità della guardia del logger: la baseline non raggiunge il ramo e non è stata provata una variante senza guardia. Non verifica emissione del log, rifiuto SQL di DELETE, retention, retry, esito incerto o concorrenza. R5 e R5B già superati; suite upstream completa non eseguita. Nessun invio upstream.
