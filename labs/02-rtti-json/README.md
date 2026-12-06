# Lab 02 — RTTI and JSON

A DTO derived from `TSynPersistent` exposes published properties. `ObjectToJson` serializes it; `ObjectLoadJson` deserializes without changing the caller's payload. Test strict JSON, a separately copied original buffer and round-trip equality. An in-place parser is not an immutable-input API.

Run `bash scripts/build-labs.sh 02-rtti-json` and `./build/labs/02-rtti-json/02-rtti-json`. Expected: exit 0, correct JSON and zero unfreed blocks. This is not a schema-validation or concurrency test.

[Italiano](README.it.md) · [Italian lesson](LESSON.it.md)
