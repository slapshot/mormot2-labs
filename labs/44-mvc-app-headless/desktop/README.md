# Lazarus/LCL desktop isolation — Lab 44 extension

Build/link reported successful on Linux x86_64 with FPC 3.2.5, Lazarus 4.8 and Qt6 on 2026-12-07; initial manual functional smoke reported below; full gate and dependency guard remain pending. Two separate native LCL executables share a single form and the existing ILabControlRoom contract. The local composition root injects the original in-memory application service; the remote composition root injects a proxy using mORMot2 THttpClientSocket and FPC JSON parsing. The remote executable must not compile the domain or concrete application. Neither imports the MVC server adapter or ORM. The existing web executable and core are unchanged.

The UI has two asset rows, liveness/health, revision, Healthy/Unhealthy buttons and explicit Refresh. No polling, event push or shared local/remote state is claimed. Synchronous socket calls are acceptable only for this loopback teaching prototype (1500 ms socket timeout, not a proven end-to-end deadline); use a bounded worker and main-thread notification in production. A failed mutation may have applied; refresh before retry. The lab API has no production authentication or TLS; never expose it beyond loopback.

## Toolchain and IDE

Use a clean official checkout, FPC 3.2.5 and Lazarus/LCL (target Lazarus 4.8). Check lazbuild --help and select an installed widgetset, e.g. gtk2 or qt6. No system installation or IDE recompilation is performed by the script. Upstream [mormot2.lpk](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/packages/lazarus/mormot2.lpk) can be opened and compiled via Package > Open Package File; add mormot2 as a project dependency if desired. The prototype instead uses explicit source/include/library paths from the selected checkout. Do not mix package PPUs from another revision or compiler. The LCL form is constructed in code, not an LFM designer resource.

```bash
export LCL_WIDGETSET=qt6
# MORMOT_DIR and optional FPC_BIN as for the other labs
bash scripts/build-desktop.sh
```

Open build/desktop/desktop-local/desktop-local.lpi or build/desktop/desktop-remote/desktop-remote.lpi in Lazarus. Generated projects refer to the committed .lpr and units. Build outputs remain private. The desktop build is opt-in and does not change the default console build-all or native test registry.

## Manual acceptance

1. Stop the lab server. Launch build/desktop/desktop-local/desktop-local. Check revision 1, two healthy assets; set router Unhealthy: revision 2, liveness unchanged, API unchanged; repeat: revision remains 2. Refresh, close and reopen: memory resets to 1. No listener needed.
2. Build the unchanged web lab with bash scripts/build-labs.sh mvc-control-room. In a separate terminal run build/labs/mvc-control-room/mvc-control-room 8098 labs/mvc-control-room/views labs/mvc-control-room/public. Keep stdin open. Open http://127.0.0.1:8098/labroom/ui/default in a browser.
3. Launch build/desktop/desktop-remote/desktop-remote 8098. Change router health in desktop; refresh browser and verify same revision/health. Change API health in browser; Refresh desktop and verify same revision/health. Repeat same command: no revision increment. Stop server and Refresh desktop: unavailable, mutation disabled, stale health cleared. Restart server and Refresh: fresh state restored.
4. Verify build dependency guard, native Lab 44 and existing web lab regressions. Record exact revision, Lazarus/widgetset, compiler, outputs and manual observations. This proves reuse and transport separation for the synthetic vertical slice only, not production persistence or security.

[Italiano](README.it.md)

## Reproduce the Qt6 toolchain on another workstation

The operator reported incompatible distribution LCL PPUs (RTL system checksum mismatch) with the custom FPC 3.2.5 compiler. A writable user-owned copy of the Lazarus 4.8 tree, a separate primary config directory, and recursive rebuilding resolved this. GTK2 linking failed because gdk-x11-2.0 and gtk-x11-2.0 were missing; Qt6 and Qt6Pas were already available. Verify the installed Qt6 libraries and the source tree locally; do not copy old PPUs between machines or modify the system Lazarus directory. Both executables completed linking via explicit lazbuild commands; the remote log reports 254505 lines, 6.5 seconds, 56 warnings, 819 hints, 80 notes. This is operator-reported build evidence, not a clean warning audit or runtime qualification. The script now exposes the equivalent options; the revised wrapper itself is NOT RUN.

```bash
# Select a user-owned copy of the Lazarus 4.8 source tree, not system PPUs.
export FPC_BIN=/usr/local/bin/fpc
export LCL_WIDGETSET=qt6
export LAZARUS_DIR=/path/to/lazarus-4.8-fpc325
export LAZARUS_PCP="$LAZARUS_DIR/config-fpc325-qt6"
export LCL_REBUILD=1
mkdir -p build/evidence/LAB44-DESKTOP
bash -o pipefail -c 'bash scripts/build-desktop.sh 2>&1 | tee build/evidence/LAB44-DESKTOP/build-qt6.log'
```

## Manual evidence — 2026-12-07

Operator-reported functional smoke: both LCL Qt6 executables linked; local form rendered initial revision 1 without a web server; the existing MVC server returned the expected JSON snapshot (revision 4), and the operator confirmed remote desktop interaction and browser visibility after manual refresh. The architectural objective is demonstrated for this synthetic vertical slice; no core source change was necessary. No automatic push implemented. Full acceptance remains open: repeat/no-op, reverse direction and reconnect require explicit evidence, dependency guard and native regression not yet reported. Local Qt6/Wayland shutdown reported EAccessViolation despite HeapTrc reporting zero unfreed Pascal blocks; cause not established; later remote XCB shutdown evidence below. Duplicate server bind on port 8098 reported EAsyncConnections followed by EAccessViolation during failure cleanup, with four unfreed blocks reported; treat as separate startup/shutdown regression, not a proven core leak. Do not mark the full gate PASS. Candidate follow-up: typed application notification after successful mutation, publish revision/invalidation outside the core lock via adapters, WebSocket/SSE web delivery and optional desktop subscription, authoritative snapshot on reconnect; no polling and no GUI imports in BOM. Persistent DB case remains untested.

## Shutdown follow-up — 2026-12-07

Operator-provided terminal output: `QT_QPA_PLATFORM=xcb ./build/desktop/desktop-remote/desktop-remote 8098` returned to the shell with no reported EAccessViolation. HeapTrc: 23,581 blocks allocated and 23,581 freed (1,347,687/1,421,000 bytes), zero unfreed blocks, true heap size/free heap 229,376 bytes. This is a successful observed remote-client shutdown with Qt6 XCB (X11, via XWayland in a Wayland session), not evidence of the native Qt Wayland backend. The operator also reports no AV with Qt Wayland, but the supplied log explicitly selects XCB; record native Wayland separately as reported, not independently established by this log. Use XCB as the observed working fallback. The earlier local-client AV is not yet resolved by this different executable's run; repeat local and remote shutdown under both backends and capture exit codes before closing the lifecycle regression. HeapTrc covers Pascal-managed allocations, not all native Qt allocations.

## Event-driven push (candidate, NOT RUN)

The application service receives optional IControlRoomEvents, emits TControlRoomChanged only for actual changes after releasing the state lock; no-op and rejection produce no event. Observer failure cannot undo the mutation. TControlRoomPush uses the existing mORMot2 async HTTP server and a raw standard WebSocket subprotocol control-room.v1 at /labroom/events, with JSON invalidation {type: control-room.changed, revision: N}. Only this raw protocol is registered, no SOA protocol. Browser and remote desktop fetch authoritative snapshot on invalidation and reconnect, not periodic state polling; browser serializes reads and LCL coalesces callbacks via Application.QueueAsyncCall and removes queued callbacks at destruction. Reconnect timer only runs when disconnected. Local desktop remains independent. Best-effort notification, not durable delivery; manual refresh remains recovery for missed events. Synchronous desktop HTTP/handshake is a loopback-only limitation. Production needs worker, authenticated tenant-scoped delivery, capacity and stronger resync guarantees. Native tests cover real change, no-op/rejection and observer failure. Smoke with two browsers and two remote desktops, mutate from each, automatic convergence, restart/reconnect and clean shutdown; run dependency guard. No new PASS claim.

## Qualification update — 2026-12-07

Operator-reported gate completed: headless and MVC native tests, desktop builds and dependency guard, independent WebSocket multi-client/resubscribe wire test (1 test, 0.330 s). A Python HTTPError ResourceWarning remains for test harness cleanup. Manual GUI smoke confirmed immediate automatic updates in the remote Lazarus client; the browser still requires manual refresh to display changes. Browser auto-update is a known non-blocking defect, deferred at low priority: [issue #2](https://github.com/slapshot/mormot2-labs/issues/2). Root cause not established; cache, WebSocket upgrade and JavaScript handling are investigation candidates only. The architecture/desktop-push objective is accepted for the lab; full cross-client GUI push, reconnect and lifecycle acceptance are not declared PASS. No polling workaround. No production persistence qualification.

## Second workstation qualification — 2026-12-07

Operator report from the shop workstation (Arch/Omarchy x86_64): FPC 3.2.5 at /usr/local/bin/fpc (symlink to /opt/fpc-fixes32/bin/fpc), Lazarus and lazarus-qt6 4.8-1, qt6-base 6.12.0-5, qt6-wayland 6.12.0-1, qt6pas 6.2.10-4, mORMot2 detached at ead6470c0c4abba78c11ca8bc157e5cfee804972. The required distribution packages and LCL sources were already present. The isolated user-owned Lazarus tree and recursive Qt6 LCL rebuild were reproduced using the desktop build wrapper. The qualification command reached NEGOZIO QUALIFICATION PASS, including desktop builds/dependency guard, headless build/native suite, MVC build/native suite (12 assertions, zero failures, zero unfreed Pascal blocks in the reported HeapTrc output), and independent WebSocket broadcast/resubscribe wire test (1 test, 0.325 s, OK). The known Python HTTPError ResourceWarning remains. Evidence path configured by the operator's command: build/evidence/LAB44-DESKTOP-NEGOZIO/gate.log (not uploaded here). GUI smoke and shutdown on this second workstation not yet reported; browser issue #2 remains open. No claim of full lifecycle or native Qt leak qualification.

## Upstream qualification — 2026-12-09

[Evidence](../../../docs/evidence/2026-12-09-upstream.md): both desktop builds and dependency guards, native MVC/headless suites and wire broadcast/resubscribe PASS (1 test, 0.329 s). Operator reports browser changes now propagate without manual refresh; original root cause not isolated. Full multi-client/reconnect/shutdown and second-site acceptance remain open. Historical observations above are dated evidence, not current requirements. The desktop does not need SQLite; use official framework sources, optional LAB_MORMOT_SHA and the selected Lazarus/Qt6 toolchain.

## Shop workstation DEV qualification — 2026-12-14

Operator-run gate on branch `dev`, HEAD `9178951da9eccbfe674479a3c8c4e9c20d1ac4ab`, with FPC 3.2.5, isolated Lazarus 4.8/LCL Qt6 and pinned mORMot2 `ead6470c0c4abba78c11ca8bc157e5cfee804972`: desktop-local and desktop-remote builds plus dependency guard PASS; headless build and native tests PASS; MVC server build and native suite PASS (12 assertions, zero failures, HeapTrc zero unfreed Pascal blocks); independent WebSocket broadcast/resubscribe wire test PASS (1 test, 0.323 s). The complete shell gate ended with `NEGOZIO DEV QUALIFICATION PASS`; because the log was not attached, detailed compiler diagnostics are represented by the operator's terminal summary. Python emits the known `ResourceWarning` for an unclosed `HTTPError 400` in the wire-test helper; the test itself passes. This records automated build/test qualification on the second workstation, not a fresh GUI smoke or complete Qt shutdown qualification. Perform graphical local and remote smoke and record exit codes/HeapTrc separately. Browser auto-refresh follow-up remains [issue #2](https://github.com/slapshot/mormot2-labs/issues/2).
