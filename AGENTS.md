# Laboratory development rules

English is primary; Italian is maintained in the same repository. No GitHub Actions. Use local FPC 3.2.5 and a clean official mORMot2 checkout. Record the actual revision for each gate; no mandatory legacy pin. Dynamic SQLite is the default; explicit static mode and LAB_MORMOT_SHA are historical reproducibility options. Do not silently change the product toolchain. Preserve lab numbers; new topics start at 41.

## Test architecture

- Native regressions use TSynTestCase and TSynTests (TSynTestsLogged where logging is needed). Register every native suite in scripts/native-suites.txt; use native assertions for internal behavior, ownership, errors, algorithms and concurrency.
- Python is reserved for external processes, independent protocol/database/format oracles, benchmark orchestration and reporting. Never replace a native assertion with Python. Do not remove historical coverage before demonstrating equivalence.
- Keep debug/HeapTrc tests separate from release benchmarks. A zero-assertion run is not a pass. Run only against synthetic fixtures in owned temporary directories or loopback.
- No PASS claim before actual execution with the recorded toolchain. Distinguish candidate source, static review, build, native regression, external integration and benchmark results.

## Publication

Explicit ownership, documented invariants, independent composition roots. Prefer existing framework primitives before implementing alternatives. Keep private product code, secrets, infrastructure details, raw evidence and unlicensed third-party code out of the public tree. Never import another repository's full history. Generated logs can expose hostnames, user names and paths; keep build/ private. Public synthetic passwords and cryptographic known-answer vectors must be clearly labeled fixture-only. Review every proposed publication and preserve attribution and license obligations. Do not mix experiments with production code.

## Editorial project

Keep the public book outline and selected sample chapters in docs/book/en and docs/book/it. Do not copy the full working manuscript or third-party books into this repository. Preserve an independent engineering narrative, source references tied to the actual revision, exercises, and explicit distinctions between measured and illustrative results. Do not grant a text or code license, publish an ebook, or enroll in an exclusive distribution program without owner approval. Raw test reports and metadata must remain local; publish aggregate, revision-specific evidence only.

## Architecture and source verification

Before adopting a named pattern, check primary sources, supersession/deprecation and alternatives, even if proposed by the operator. MGM is historical; MVC-App is Bulka's successor. Map the roles to existing components first; never add a forwarding layer without a distinct responsibility. Keep application contracts independent of presentation and persistence details. See [Lab 44](labs/44-mvc-app-headless/README.md). Mark source review and candidate tests separately from executed results.

## Build orchestration and closure

Use scripts/benchmark-build.py for independent console builds; four jobs is the conservative measured-host recommendation, not a universal optimum. Keep generated logs private and do not overlap other build/test processes. Runtime benchmarks remain isolated/sequential; regress final parallel binaries independently. Record wall time, worker count, provenance and limitations; do not equate build speedup with runtime speedup. Close increments with evidence, bilingual documentation, explicit open issues and branch consolidation. Preserve historical toolchain references in dated evidence. No new worktree or component unless justified.


## Standard Object Pascal condiviso (v0.2)

Prima di modificare o scrivere Object Pascal leggere [FORMATTING](docs/standards/FORMATTING.md) e [NAMING](docs/standards/NAMING.md); consultare gli altri standard solo se pertinenti. [Revisione della fonte](docs/standards/SOURCE.md). Prevalgono contratti, ADR, convenzioni, compatibilità e gate del progetto. Applicare le regole al nuovo codice fin dall'inizio. A fine intervento, se disponibile, eseguire `op-format-check` solo sui file Pascal nuovi o modificati di propria competenza. Il controllo è consultivo; non riformattare sorgenti estranei, dipendenze, fixture o file di altri agenti. Applicare il diff solo se esplicitamente autorizzato; compilare ed eseguire i test ordinari. Se lo strumento manca o è bloccato, segnalarlo senza installarlo né bloccare il lavoro. Le specifiche prevalgono su JCF. Vedi [ADOPTION.md](docs/standards/ADOPTION.md).
