# Lazarus/LCL desktop isolation — Lab 44 extension

Candidate, NOT RUN. Two separate native LCL executables share a single form and the existing ILabControlRoom contract. The local composition root injects the original in-memory application service; the remote composition root injects a proxy using mORMot2 THttpClientSocket and FPC JSON parsing. The remote executable must not compile the domain or concrete application. Neither imports the MVC server adapter or ORM. The existing web executable and core are unchanged.

The UI has two asset rows, liveness/health, revision, Healthy/Unhealthy buttons and explicit Refresh. No polling, event push or shared local/remote state is claimed. Synchronous socket calls are acceptable only for this loopback teaching prototype (1500 ms socket timeout, not a proven end-to-end deadline); use a bounded worker and main-thread notification in production. A failed mutation may have applied; refresh before retry. The lab API has no production authentication or TLS; never expose it beyond loopback.

## Toolchain and IDE

Use the existing pinned checkout, FPC 3.2.5 and Lazarus/LCL (target Lazarus 4.8). Check lazbuild --help and select an installed widgetset, e.g. gtk2 or qt6. No system installation or IDE recompilation is performed by the script. Upstream [mormot2.lpk](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/packages/lazarus/mormot2.lpk) can be opened and compiled via Package > Open Package File; add mormot2 as a project dependency if desired. The prototype instead uses pinned explicit source/include/library paths. Do not mix package PPUs from another revision or compiler. The LCL form is constructed in code, not an LFM designer resource.

```bash
export LCL_WIDGETSET=gtk2
# MORMOT_DIR and optional FPC_BIN as for the other labs
bash scripts/build-desktop.sh
```

Open build/desktop/desktop-local/desktop-local.lpi or build/desktop/desktop-remote/desktop-remote.lpi in Lazarus. Generated projects refer to the committed .lpr and units. Build outputs remain private. The desktop build is opt-in and does not change the default console build-all or native test registry.

## Manual acceptance

1. Stop the lab server. Launch build/desktop/desktop-local/desktop-local. Check revision 1, two healthy assets; set router Unhealthy: revision 2, liveness unchanged, API unchanged; repeat: revision remains 2. Refresh, close and reopen: memory resets to 1. No listener needed.
2. Build the unchanged web lab with bash scripts/build-labs.sh mvc-control-room. In a separate terminal run build/labs/mvc-control-room/mvc-control-room 8098 labs/mvc-control-room/views labs/mvc-control-room/public. Keep stdin open. Open http://127.0.0.1:8098/labroom/ui/default in a browser.
3. Launch build/desktop/desktop-remote/desktop-remote 8098. Change router health in desktop; refresh browser and verify same revision/health. Change API health in browser; Refresh desktop and verify same revision/health. Repeat same command: no revision increment. Stop server and Refresh desktop: unavailable, mutation disabled, stale health cleared. Restart server and Refresh: fresh state restored.
4. Verify build dependency guard, native Lab 44 and existing web lab regressions. Record exact pin, Lazarus/widgetset, compiler, outputs and manual observations. This proves reuse and transport separation for the synthetic vertical slice only, not production persistence or security.

[Italiano](README.it.md)
