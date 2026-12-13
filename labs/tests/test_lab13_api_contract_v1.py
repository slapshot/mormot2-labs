"""Black-box HTTP contract tests for a real mORMot2 raw HTTP adapter.

No external HTTP dependencies; all binding and probing stay on loopback.
The service uses fake read models and has no authorization: never deploy it.
"""

from __future__ import annotations

import http.client
import json
import os
import re
import signal
import socket
import subprocess
import time
import unittest
from contextlib import contextmanager

from external_support import (
    ROOT,
    binary_path,
    heaptrc_environment,
    heaptrc_report_clean,
    http_oracle_workspace,
    read_heaptrc,
    request,
)
from source_support import uses_of


LAB = "13-api-contract-v1"
BIN = binary_path(LAB)
BASE = ROOT / "labs" / LAB


@contextmanager
def serve(transport=None, workers=2, option=None):
    if not BIN.is_file():
        raise AssertionError(f"Missing built Lab 13 executable: {BIN}")
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
    with http_oracle_workspace("mormot-lab13-http-") as folder:
        heap = folder / "heaptrc.log"
        command = [str(BIN), str(port)] + ([] if transport is None else [transport, str(workers)])
        if option is not None:
            command.append(option)
        # Explicit diagnostic mode only: the normal regression gate is unchanged.
        debugger = os.environ.get("LAB15_DIAGNOSTIC_GDB") if transport == "async" else None
        if debugger:
            command = [
                debugger, "-nx", "-q", "--batch", "--return-child-result",
                "-ex", "set confirm off",
                "-ex", "set pagination off",
                "-ex", "set debuginfod enabled off",
                "-ex", "set print thread-events off",
                "-ex", "set disable-randomization off",
                "-ex", "set startup-with-shell off",
                "-ex", "handle SIGSEGV SIGABRT SIGBUS stop print pass",
                "-ex", "run",
                "-ex", "python exec(\"if gdb.selected_inferior().pid:\\n    print('LAB15_GDB_STOPPED')\\n    gdb.execute('thread apply all bt full')\\n    gdb.execute('info registers')\\n    gdb.execute('quit 125')\")",
                "--args", *command,
            ]
        proc = subprocess.Popen(
            command,
            cwd=ROOT,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env=heaptrc_environment(heap),
            start_new_session=bool(debugger),
        )
        output = ""
        try:
            deadline = time.monotonic() + (30 if debugger else 10)
            while time.monotonic() < deadline:
                if proc.poll() is not None:
                    raise AssertionError(f"Lab13 stopped at startup: {proc.returncode}")
                try:
                    with socket.create_connection(("127.0.0.1", port), timeout=0.2):
                        break
                except OSError:
                    time.sleep(0.04)
            else:
                raise AssertionError("Lab13 HTTP did not bind 127.0.0.1 in time")
            yield f"http://127.0.0.1:{port}"
        finally:
            if proc.poll() is None and proc.stdin is not None:
                try:
                    proc.stdin.write("\n")
                    proc.stdin.flush()
                except BrokenPipeError:
                    pass
            try:
                stdout, stderr = proc.communicate(timeout=30 if debugger else 8)
            except subprocess.TimeoutExpired:
                if debugger:
                    # Kill only the session we spawned, including its inferior.
                    try:
                        os.killpg(proc.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                else:
                    proc.kill()
                stdout, stderr = proc.communicate(timeout=5)
            output = stdout + "\n" + stderr
            (folder / "server.log").write_text(output)
            report = read_heaptrc(heap)
            if proc.returncode != 0:
                raise AssertionError(
                    f"Lab13 exited {proc.returncode}:\n{output}\n{report}"
                )
            if transport is not None and (
                f'READY lab13 127.0.0.1:{port} transport={transport} workers={workers}' not in output
            ):
                raise AssertionError(f'Unexpected transport/worker configuration:\n{output}')
            if option is not None and f"workers={workers} options={option}" not in output:
                raise AssertionError(f"Opzione server non confermata: {output}")
            if not heaptrc_report_clean(report):
                raise AssertionError(
                    f"Lab13 HeapTrc failed:\n{report}\n{output}"
                )


class Lab13ApiContractTests(unittest.TestCase):
    def test_real_http_service_health_and_asset_dtos(self):
        with serve() as base:
            code, headers, body = request("GET", f"{base}/api/v1/health")
            self.assertEqual(code, 200)
            self.assertIn("application/json", headers.get("Content-Type", ""))
            self.assertEqual(headers.get("Cache-Control"), "no-store")
            self.assertEqual(json.loads(body), {
                "status": "ok", "service": "lab-service",
                "apiVersion": "1",
            })
            for key, expect in (
                ("edge-01", ("alive", "healthy", "enabled")),
                ("edge-02", ("late", "degraded", "maintenance")),
            ):
                with self.subTest(asset=key):
                    code, headers, body = request(
                        "GET", f"{base}/api/v1/assets/{key}/health"
                    )
                    self.assertEqual(code, 200)
                    self.assertIn("application/json", headers.get("Content-Type", ""))
                    data = json.loads(body)
                    self.assertEqual(set(data), {
                        "assetId", "liveness", "functionalHealth",
                        "adminMode", "lastObservedAtMs",
                    })
                    self.assertEqual(data["assetId"], key)
                    self.assertEqual(
                        (data["liveness"], data["functionalHealth"], data["adminMode"]),
                        expect,
                    )
                    self.assertIsInstance(data["lastObservedAtMs"], int)
                    self.assertGreater(data["lastObservedAtMs"], 0)

    def test_real_http_errors_are_structured_and_strict(self):
        with serve() as base:
            tests = (
                ("GET", "/api/v1/assets/missing/health", 404, "asset_not_found"),
                ("GET", "/api/v1/assets/BadId/health", 400, "invalid_asset_id"),
                ("GET", "/api/v1/assets//health", 400, "invalid_asset_id"),
                ("GET", "/api/v1/assets/edge-01/other", 404, "not_found"),
                ("GET", "/api/v2/health", 404, "not_found"),
                ("GET", "/health", 404, "not_found"),
                ("POST", "/api/v1/health", 405, "method_not_allowed"),
                ("POST", "/api/v1/assets/edge-01/health", 405, "method_not_allowed"),
            )
            for method, path, expected_status, expected_error in tests:
                with self.subTest(path=path, method=method):
                    code, headers, body = request(method, base + path)
                    self.assertEqual(code, expected_status)
                    doc = json.loads(body)
                    self.assertEqual(set(doc), {"error"})
                    self.assertEqual(set(doc["error"]), {"code", "message"})
                    self.assertEqual(doc["error"]["code"], expected_error)
                    self.assertTrue(doc["error"]["message"])
                    self.assertEqual(headers.get("Cache-Control"), "no-store")
                    if expected_status == 405:
                        self.assertEqual(headers.get("Allow"), "GET")

    def test_source_dependencies_and_cli_guard(self):
        expected = {
            "lab.api.contracts": set(),
            "lab.api.fake": {"lab.api.contracts"},
            "lab.api.presenter": {"lab.api.contracts"},
            "lab.api.http": {"lab.api.contracts", "lab.api.presenter"},
        }
        for unit, dependencies in expected.items():
            with self.subTest(unit=unit):
                imports = uses_of(BASE / (unit + ".pas"))
                self.assertEqual(
                    {x for x in imports if x.startswith("lab.")}, dependencies
                )
                self.assertFalse(
                    any(x.startswith(("mormot.orm", "mormot.rest.sqlite", "sqlite"))
                        for x in imports),
                    f"API adapter/DTO imported ORM/SQL: {unit} {imports}",
                )
        controller = (BASE / "lab.api.http.pas").read_text()
        # Un riferimento nel commento (es. "non crea TOrm") non
        # costituisce una dipendenza: controllare il codice, non la prosa.
        # Questo lab usa commenti //; non e' un parser Pascal completo.
        controller_code = re.sub(r"//[^\r\n]*", "", controller)
        self.assertIsNone(
            re.search(r"\bTOrm[A-Za-z0-9_]*\b", controller_code),
            "The HTTP controller must not reference ORM entity types",
        )
        self.assertNotIn("FServer.Orm", controller_code)
        # Regressione del filtro: ignorare i commenti senza nascondere
        # veri nomi ORM presenti nel codice eseguibile.
        self.assertIsNone(re.search(
            r"\bTOrm[A-Za-z0-9_]*\b",
            re.sub(r"//[^\r\n]*", "", "// no TOrm here\nclass TDto;"),
        ))
        self.assertIsNotNone(re.search(
            r"\bTOrm[A-Za-z0-9_]*\b",
            re.sub(r"//[^\r\n]*", "", "// comment\nvar row: TOrmAsset;"),
        ))
        for args in (("-1",), ("0",), ("65536",), ("wat",), ("1234", "1235"),
                     ("1234", "other", "2"), ("1234", "async", "0"),
                     ("1234", "sync", "17"), ("1234", "async", "wat"),
                     ("1234", "async", "2", "extra"),
                     ("1234", "sync", "4", "intern"),
                     ("1234", "async", "4", "pipelining"),
                     ("1234", "async", "4", "smooth,affinity")):
            with self.subTest(args=args):
                proc = subprocess.run(
                    [str(BIN), *args], cwd=ROOT, capture_output=True,
                    text=True, timeout=5,
                )
                self.assertEqual(proc.returncode, 2, proc.stdout + proc.stderr)

    def test_runtime_transports_preserve_contract_and_keepalive(self):
        paths = (
            ("GET", "/api/v1/health", 200, None),
            ("GET", "/api/v1/assets/edge-01/health", 200, None),
            ("GET", "/api/v1/assets/edge-02/health", 200, None),
            ("GET", "/api/v1/assets/missing/health", 404, "asset_not_found"),
            ("GET", "/api/v1/assets/BadId/health", 400, "invalid_asset_id"),
            ("POST", "/api/v1/health", 405, "method_not_allowed"),
        )
        baseline = None
        for transport in ("sync", "async"):
            for workers in (1, 2, 4, 8, 16):
                with self.subTest(transport=transport, workers=workers):
                    with serve(transport, workers) as base:
                        conn = http.client.HTTPConnection("127.0.0.1", int(base.rsplit(":", 1)[1]), timeout=3)
                        try:
                            observations = []
                            first_socket = None
                            for method, path, expected_status, error in paths:
                                conn.request(method, path)
                                response = conn.getresponse()
                                body = json.loads(response.read())
                                self.assertEqual(response.status, expected_status)
                                self.assertIn("application/json", response.getheader("Content-Type", ""))
                                self.assertEqual(response.getheader("Cache-Control"), "no-store")
                                if error:
                                    self.assertEqual(body["error"]["code"], error)
                                if expected_status == 405:
                                    self.assertEqual(response.getheader("Allow"), "GET")
                                if expected_status == 200:
                                    if first_socket is None:
                                        first_socket = conn.sock
                                        self.assertIsNotNone(first_socket)
                                    else:
                                        self.assertIs(conn.sock, first_socket, "HTTP/1.1 connection was not reused")
                                observations.append((response.status, body))
                            if baseline is None:
                                baseline = observations
                            else:
                                self.assertEqual(observations, baseline)
                        finally:
                            conn.close()

    def test_lab16_async_options_preserve_contract(self):
        # Stesso controller, stesso DTO; cambiano soltanto le opzioni del server.
        baseline = None
        for option in ("baseline", "intern", "smooth", "affinity", "nostats"):
            with self.subTest(option=option):
                with serve("async", 4, option) as base:
                    conn = http.client.HTTPConnection("127.0.0.1", int(base.rsplit(":", 1)[1]), timeout=3)
                    try:
                        observations = []
                        first_socket = None
                        for method, path, expected in (
                            ("GET", "/api/v1/health", 200),
                            ("GET", "/api/v1/assets/edge-01/health", 200),
                            ("GET", "/api/v1/assets/edge-02/health", 200),
                            ("GET", "/api/v1/assets/missing/health", 404),
                            ("POST", "/api/v1/health", 405),
                        ):
                            conn.request(method, path)
                            response = conn.getresponse()
                            body = json.loads(response.read())
                            self.assertEqual(response.status, expected)
                            self.assertIn("application/json", response.getheader("Content-Type", ""))
                            self.assertEqual(response.getheader("Cache-Control"), "no-store")
                            if expected == 200:
                                if first_socket is None:
                                    first_socket = conn.sock
                                    self.assertIsNotNone(first_socket)
                                else:
                                    self.assertIs(conn.sock, first_socket)
                            if expected == 405:
                                self.assertEqual(response.getheader("Allow"), "GET")
                            observations.append((response.status, body))
                        if baseline is None:
                            baseline = observations
                        else:
                            self.assertEqual(observations, baseline)
                    finally:
                        conn.close()

    def test_openapi_schema_tracks_real_responses(self):
        doc = json.loads((BASE / "openapi.json").read_text(encoding="utf-8"))
        self.assertEqual(doc["openapi"], "3.1.0")
        self.assertEqual(set(doc["paths"]), {
            "/api/v1/health", "/api/v1/assets/{id}/health"
        })
        paths = doc["paths"]
        self.assertEqual(set(paths["/api/v1/health"]), {"get"})
        self.assertEqual(set(paths["/api/v1/assets/{id}/health"]), {"get"})
        response = paths["/api/v1/assets/{id}/health"]["get"]["responses"]
        self.assertTrue({"200", "400", "404", "405"}.issubset(response))
        schema = doc["components"]["schemas"]["AssetHealth"]
        self.assertEqual(set(schema["required"]), {
            "assetId", "liveness", "functionalHealth", "adminMode",
            "lastObservedAtMs",
        })
        self.assertEqual(schema["properties"]["liveness"]["enum"],
                         ["unknown", "alive", "late", "offline"])
        self.assertEqual(schema["properties"]["functionalHealth"]["enum"],
                         ["unknown", "healthy", "degraded", "failed"])
        self.assertEqual(schema["properties"]["adminMode"]["enum"],
                         ["enabled", "maintenance", "paused"])


if __name__ == "__main__":
    unittest.main()
