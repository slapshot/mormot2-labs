# Lab 44 — MVC-App headless isolation

Native and desktop qualification reported PASS on 9 December 2026; see [upstream evidence](../../docs/evidence/2026-12-09-upstream.md). This is a separate executable using the exact domain, contracts and application units of [MVC control room](../mvc-control-room/README.md); no duplicated core, database, HTTP listener or MVC adapter. The existing browser executable remains unchanged. The service is an in-memory implementation, not a proof of interchangeable durable persistence.

## Architecture

Bulka explicitly supersedes his MGM pattern with [MVC-App](https://abulka.github.io/patterns/mvca-pattern/). In this server-oriented adaptation the existing application service supplies the Application role, and the mORMot MVC class supplies a presentation Controller/ViewModel. No new forwarding layer is required. Controllers and headless callers share ILabControlRoom; the core does not import presentation units. The application contract returns snapshots rather than mutable domain objects. [HexMVC](https://abulka.github.io/patterns/hexmvc/) and [Ports & Adapters](https://alistair.cockburn.us/hexagonal-architecture/) motivate additional persistence ports when a real boundary exists.

Historical source references (revision originally inspected): [IMvcApplication / TMvcApplication](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.mvc.pas#L737-L798), [TMvcApplicationRest / runner](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/rest/mormot.rest.mvc.pas#L40-L251). The latter exposes RestModel and can register ORM helpers; neither is needed by the lab controller. Explicitly select publication options; production requires auth, CSRF, tenant isolation and cache/lifecycle validation.

## Gate

From repository root, with FPC 3.2.5 and MORMOT_DIR pointing to a clean official checkout:

```bash
bash scripts/build-labs.sh 44-mvc-app-headless
build/labs/44-mvc-app-headless/44-mvc-app-headless
```

The build uses a fresh unit directory for this lab and rejects compiled lab MVC/action units and mORMot MVC/REST/ORM/DB units. This is a build-time guard, not a general static dependency analyzer. Tests cover two interface references to the same service, mutation and independent query, lifetime, detached snapshots, invalid input and idempotent no-op. Run the existing control-room native and external HTTP regressions separately. Future increment: persistence adapter contract with memory/SQLite parity, transaction failures, typed post-commit events and unsubscribe/concurrency checks. No new measured results claimed.

[Italiano](README.it.md)

## LCL desktop extension

[Local and remote Lazarus executables](desktop/README.md), candidate, opt-in build and bidirectional smoke.

## Qualification update — 2026-12-07

Operator-reported gate completed: headless and MVC native tests, desktop builds and dependency guard, independent WebSocket multi-client/resubscribe wire test (1 test, 0.330 s). A Python HTTPError ResourceWarning remains for test harness cleanup. Manual GUI smoke confirmed immediate automatic updates in the remote Lazarus client; the browser still requires manual refresh to display changes. Browser auto-update is a known non-blocking defect, deferred at low priority: [issue #2](https://github.com/slapshot/mormot2-labs/issues/2). Root cause not established; cache, WebSocket upgrade and JavaScript handling are investigation candidates only. The architecture/desktop-push objective is accepted for the lab; full cross-client GUI push, reconnect and lifecycle acceptance are not declared PASS. No polling workaround. No production persistence qualification.

## Shop workstation DEV qualification — 2026-12-14

Operator-run gate on branch `dev`, HEAD `9178951da9eccbfe674479a3c8c4e9c20d1ac4ab`, with FPC 3.2.5, isolated Lazarus 4.8/LCL Qt6 and pinned mORMot2 `ead6470c0c4abba78c11ca8bc157e5cfee804972`: desktop-local and desktop-remote builds plus dependency guard PASS; headless build and native tests PASS; MVC server build and native suite PASS (12 assertions, zero failures, HeapTrc zero unfreed Pascal blocks); independent WebSocket broadcast/resubscribe wire test PASS (1 test, 0.323 s). The complete shell gate ended with `NEGOZIO DEV QUALIFICATION PASS`; because the log was not attached, detailed compiler diagnostics are represented by the operator's terminal summary. Python emits the known `ResourceWarning` for an unclosed `HTTPError 400` in the wire-test helper; the test itself passes. This records automated build/test qualification on the second workstation, not a fresh GUI smoke or complete Qt shutdown qualification. Perform graphical local and remote smoke and record exit codes/HeapTrc separately. Browser auto-refresh follow-up remains [issue #2](https://github.com/slapshot/mormot2-labs/issues/2).
