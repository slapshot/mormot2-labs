# Lab 54B — Native filesystem

Status: CANDIDATE / NOT_RUN. [Italiano](README.it.md).

Four methods: BinaryFile (5 assertions), EmptyAndMissing (4), PrivatePermissions (4), LinkAndSpecialTypes (7). Total 20. Linux-only synthetic files in an exclusively created per-method directory under the current test working directory; no recursive deletion. POSIX calls create fixtures and check kernel metadata independently of mORMot2.

Source review at bf51968f4862d197727495dcf264783830fbb0d8: [StringFromFile](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/src/core/mormot.core.os.pas#L8522-L8543), [FileFromString](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/src/core/mormot.core.os.pas#L8621-L8641), [FileExists](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/src/core/mormot.core.os.posix.inc#L1959-L1966). Empty content and missing file both yield an empty result; existence is not a regular-file check. Do not open a FIFO using ordinary blocking file helpers. Use explicit bounded descriptor-based reads for untrusted credentials, deferred to 54B2. Mode assertions check metadata, not effective access. No Agent contract is qualified by this fixture lab alone.

Gate: all four methods, exactly 20 assertions, no failures, exit 0, HeapTrc zero, no residual fixture directories. Run `bash scripts/test-native.sh 54b-native-filesystem`. Record actual pin and compiler.
