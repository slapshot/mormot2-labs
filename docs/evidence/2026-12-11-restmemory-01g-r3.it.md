# RESTMEMORY-01G-R3 — Add ORM diretto (11 dicembre 2026)

[Provenienza e risultati completi](2026-12-11-restmemory-01g-r3.md).

Controllo ordinario 11/11; diagnostica 12/14, exit 1, zero leak. Checksum verificato. Il rifiuto SQL con ID automatico restituisce 0, quello con ID esplicito restituisce 42 nonostante zero righe. Anche l'ID duplicato restituisce 42, preservando la riga originale. Entrambi i controlli positivi passano. Il problema è riprodotto senza batch o dirty tracking.

R4 confronterà head upstream pulito e commit correttivo esclusivamente locale in worktree isolato; patch non ancora qualificata. Cancellazione finale e retry rimangono problemi distinti. Nessun invio upstream.
