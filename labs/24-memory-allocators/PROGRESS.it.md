# Registro dei gate MM-REQUAL-01 — 13 dicembre 2026

[English](PROGRESS.md) · [Evidenze delle misure](../../docs/evidence/2026-12-13-mm-requal-01.it.md)

Tutti i gate hanno usato la base del laboratorio `7a00b56d495f390c2289b146ddc9ee4b5cccbb88` più il diff della campagna, FPC 3.2.5 e mORMot2 ufficiale pulito alla revisione `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff` su Omarchy.

| Gate | Esito |
|---|---|
| M1 | PASS. Recuperate matrice e verifiche storiche della CLI del Lab 24. Revisione dei sorgenti upstream effettivi e verifica di ogni allocatore release tramite mappa di link e indirizzi a runtime. Il SERVER diagnostico ha rilevato un singolo leak intenzionale e ha superato il controllo negativo. |
| M2 | PASS. Sei suite native con 186 asserzioni, HeapTrc in debug RTL, otto verifiche storiche della CLI, 48 prove in matrice, due trasferimenti da 200.000 elementi e due churn sequenziali da 600 s. Anche lo smoke è passato. |
| M3 | PASS per Omarchy. L'archivio privato della campagna completa include le evidenze bilingui e il diff revisionato ed è accompagnato dal file SHA-256. La directory Git in sola lettura lascia il commit all'operatore. |

La replica su Debian 13 resta aperta in attesa di un host disponibile. Le future misure SCALE-01 richiedono HTTP ad alta concorrenza, un generatore indipendente e un carico misto con stato. La qualifica del Lab 24 di novembre e HTTP-BASE-01 mantengono il proprio perimetro di misura. [Protocollo di qualifica](REQUALIFICATION.md) · [HTTP-BASE-01](../../docs/evidence/2026-12-13-http-base-01.it.md)
