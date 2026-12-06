# Lab 02 — RTTI e JSON

Un DTO `TSynPersistent` espone proprietà published. `ObjectToJson` serializza e `ObjectLoadJson` deserializza senza alterare il payload. Verificare JSON rigoroso, copia indipendente del buffer e uguaglianza dei campi.

Compilazione: `bash scripts/build-labs.sh 02-rtti-json`. Esegui `./build/labs/02-rtti-json/02-rtti-json`. Attesi exit 0, JSON corretto e zero leak. Non dimostra validazione schema o concorrenza.

[English](README.md) · [Lezione](LESSON.it.md)
