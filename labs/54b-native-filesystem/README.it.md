# Lab 54B — File system nativo

Stato: CANDIDATE / NOT_RUN. [English e riferimenti al sorgente](README.md).

Quattro metodi: BinaryFile (5 assertion), EmptyAndMissing (4), PrivatePermissions (4), LinkAndSpecialTypes (7). Totale 20. Fixture sintetiche Linux in directory esclusiva per metodo, sotto la working directory del test. Cleanup non ricorsivo, limitato ai nomi di proprietà. I/O mORMot2, confronto dei byte tramite TFileStream, metadati indipendenti tramite BaseUnix.

FileExists non garantisce un file regolare. StringFromFile restituisce stringa vuota sia per file vuoto sia per file mancante; non usare per input non fidato senza limiti e validazione del descrittore. Non apriamo il FIFO. Le verifiche dei permessi riguardano il mode, non l'accesso effettivo. Lettura limitata e sicura rinviata a 54B2. Nessuna prova applicativa dell'Agent viene ancora sostituita.

Gate: tutti i quattro metodi, 20 assertion, zero fallimenti, exit 0, HeapTrc zero e nessuna directory fixture residua. `bash scripts/test-native.sh 54b-native-filesystem`.
