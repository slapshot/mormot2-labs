"""External routing tests; native behavior is tested in Pascal."""
import json
import socket
import subprocess
import tempfile
import time
import unittest
import urllib.error
from pathlib import Path
from external_support import ROOT, binary_path, heaptrc_environment, heaptrc_report_clean, read_heaptrc, request
TIMEOUT_SECONDS = 20

class Lab06HttpTests(unittest.TestCase):
    def test_06_rejects_invalid_port(self) -> None:
        binary = binary_path("06-http-routing")
        proc = subprocess.run(
            [str(binary), "0"],
            cwd=ROOT,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=TIMEOUT_SECONDS,
            check=False,
        )
        self.assertNotEqual(proc.returncode, 0, "Invalid port must be rejected")
        self.assertIn("Port out of allowed range", proc.stdout + proc.stderr)

    def test_06_http_real_requests_and_shutdown(self) -> None:
        """Avvia il server effettivo, esercita 200/404/405 e lo ferma sempre."""
        binary = binary_path("06-http-routing")

        # Port=0 fa scegliere al kernel una porta effimera. Il programma Pascal
        # la ricevera' dopo la chiusura del socket: non apriamo alcun indirizzo
        # esterno e riduciamo le collisioni con altri lab/servizi.
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as probe:
            probe.bind(("127.0.0.1", 0))
            port = probe.getsockname()[1]
        base = f"http://127.0.0.1:{port}"

        # La stessa configurazione HeapTrc vale per il server HTTP reale.
        heap_tmp = tempfile.TemporaryDirectory(prefix="mormot-heaptrc-")
        self.addCleanup(heap_tmp.cleanup)
        heap_log = Path(heap_tmp.name) / "heaptrc.log"
        proc = subprocess.Popen(
            [str(binary), str(port)],
            cwd=ROOT,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env=heaptrc_environment(heap_log),
        )
        output = ""
        success = False
        try:
            deadline = time.monotonic() + 10
            while time.monotonic() < deadline:
                if proc.poll() is not None:
                    self.fail(f"Lab 06 exited before server readiness: {proc.returncode}")
                try:
                    status, headers, payload = request("GET", base + "/lab")
                    if status == 200:
                        break
                except urllib.error.URLError:
                    pass
                time.sleep(0.1)
            else:
                self.fail("Lab 06 did not become ready on loopback")

            self.assertEqual(status, 200)
            self.assertEqual(
                json.loads(payload), {"lab": "http-routing", "status": "ok"}
            )
            self.assertIn("application/json", headers.get("Content-Type", ""))

            missing, _, missing_body = request("GET", base + "/missing")
            self.assertEqual(missing, 404)
            self.assertEqual(json.loads(missing_body), {"error": "not_found"})

            denied, denied_headers, denied_body = request("POST", base + "/lab")
            self.assertEqual(denied, 405)
            self.assertEqual(denied_headers.get("Allow"), "GET")
            self.assertEqual(
                json.loads(denied_body), {"error": "method_not_allowed"}
            )
            success = True
        finally:
            # Il server del lab legge ENTER; timeout + kill impedisce che un
            # errore lasci un processo o una porta occupata sul computer.
            try:
                if proc.poll() is None:
                    stdout, stderr = proc.communicate(input="\n", timeout=7)
                else:
                    stdout, stderr = proc.communicate(timeout=2)
            except subprocess.TimeoutExpired:
                proc.kill()
                stdout, stderr = proc.communicate()
            output = stdout + "\n" + stderr

        if success:
            self.assertEqual(proc.returncode, 0, f"Shutdown failed:\n{output}")
            report = read_heaptrc(heap_log)
            self.assertTrue(
                heaptrc_report_clean(report),
                f"HTTP lab HeapTrc is missing, truncated or leaking:\n"
                f"{report}\nProcess output:\n{output}",
            )



