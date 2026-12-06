# Lab 31 — Compression

Compare SynLZ, Lizard variants, Deflate frame and gzip with synthetic byte fixtures. Run from a temporary directory containing input.bin (maximum 16 MiB); encoded.bin and decoded.bin are created there. Modes: synlz, lizard, lizard-fast, lizard-huffman, deflate-frame, gzip. CRC is not authentication; this lab does not qualify hostile-input decoding.

Build: `bash scripts/build-labs.sh 31-compression`. Status: historical source reviewed and imported; independent runtime qualification pending.

[Italiano](README.it.md)
