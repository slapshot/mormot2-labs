# Lab 30 — Data collections

Compare TDynArray, IList and RTL lists; hashed arrays and dictionaries; record arrays, object lists and a single-owner identity map; UTF-8 validation and conversion. Modes: dyn-list, generic-list, rtl-list, hashed, hashed-grow, dictionary, rtl-dictionary, records, objects, identity, unicode. All inputs are synthetic. The two Find probes do not prove the binary-search code path; see Lab 41 and 42. A borrowed identity-map result is valid only while its owner lives. No concurrency or eviction.

Build: `bash scripts/build-labs.sh 30-data-collections`. Status: historical source reviewed and imported; independent runtime qualification pending.

[Italiano](README.it.md)
