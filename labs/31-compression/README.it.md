# Lab 31 — Compressione

Confronta SynLZ, Lizard, Deflate e gzip con fixture sintetiche. Eseguire in una directory temporanea contenente input.bin (max 16 MiB); genera encoded.bin e decoded.bin. Modalità: synlz, lizard, lizard-fast, lizard-huffman, deflate-frame, gzip. CRC non è autenticazione; il lab non qualifica decoder con input ostili.

Build: `bash scripts/build-labs.sh 31-compression`. Stato: sorgente storico revisionato e importato; qualifica runtime autonoma da eseguire.

[English](README.md)
