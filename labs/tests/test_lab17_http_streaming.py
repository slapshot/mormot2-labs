"""Test black-box del server autonomo del Lab 17."""
import hashlib
import runpy
import subprocess
import tempfile
import unittest
from pathlib import Path
from external_support import (
    ROOT, binary_path, heaptrc_environment, heaptrc_report_clean, read_heaptrc,
)

LAB = "17-http-streaming"
BIN = binary_path(LAB)
MOD = runpy.run_path(str(ROOT / "scripts/benchmark-lab17.py"))


class Lab17StreamingTests(unittest.TestCase):
    def test_cli_rejects_invalid_configuration(self):
        with tempfile.TemporaryDirectory() as folder:
            file = Path(folder) / "payload.bin"
            file.write_bytes(b"test")
            for args in ((), ("1234", "sync"), ("0", "async", str(file)),
                         ("1234", "unknown", str(file)),
                         ("1234", "async", str(file) + ".missing")):
                with self.subTest(args=args), tempfile.TemporaryDirectory() as logs:
                    heap = Path(logs) / "heaptrc.log"
                    result = subprocess.run(
                        [str(BIN), *args], capture_output=True, timeout=5,
                        env=heaptrc_environment(heap),
                    )
                    output = (result.stdout + result.stderr).decode(errors="replace")
                    report = read_heaptrc(heap)
                    self.assertEqual(result.returncode, 2, output + "\n" + report)
                    self.assertIn("Uso:", output)
                    self.assertNotIn("READY", output)
                    self.assertTrue(heaptrc_report_clean(report), output + "\n" + report)

    def test_file_contracts_on_both_transports(self):
        for transport in ("sync", "async"):
            with self.subTest(transport=transport), tempfile.TemporaryDirectory() as folder:
                directory = Path(folder)
                file = directory / "payload.bin"
                expected = MOD["fixture"](file, 128 * 1024)
                with MOD["server"](BIN, directory, transport, file, debug=True) as (_, port):
                    req = MOD["request"]
                    status, headers, body = req(port, "GET", "/payload")
                    self.assertEqual(status, 200)
                    self.assertEqual(headers["content-type"], "application/octet-stream")
                    self.assertEqual(hashlib.sha256(body).hexdigest(), expected)
                    status, headers, body = req(port, "HEAD", "/payload")
                    self.assertEqual(status, 200)
                    self.assertEqual(int(headers["content-length"]), file.stat().st_size)
                    self.assertEqual(body, b"")
                    status, headers, body = req(port, "GET", "/payload", {"Range": "bytes=123-456"})
                    self.assertEqual(status, 206)
                    self.assertEqual(headers["content-range"], f"bytes 123-456/{file.stat().st_size}")
                    self.assertEqual(body, file.read_bytes()[123:457])
                    status, _, _ = req(port, "GET", "/payload", {"Range": "bytes=999999-"})
                    self.assertEqual(status, 416)
                    self.assertEqual(req(port, "GET", "/other")[0], 404)
                    status, headers, _ = req(port, "POST", "/payload")
                    self.assertEqual(status, 405)
                    self.assertEqual(headers["allow"], "GET, HEAD")
                    MOD["health"](port)
                self.assertTrue(heaptrc_report_clean(read_heaptrc(directory / "heaptrc.log")),
                                read_heaptrc(directory / "heaptrc.log"))

    def test_large_file_stream_integrity(self):
        # 8 MiB: oltre la soglia di buffering in memoria del pin x86_64.
        size = 8 * 1024 * 1024
        for transport in ("sync", "async"):
            with self.subTest(transport=transport), tempfile.TemporaryDirectory() as folder:
                directory = Path(folder)
                file = directory / "payload.bin"
                expected = MOD["fixture"](file, size)
                with MOD["server"](BIN, directory, transport, file, debug=True) as (proc, port):
                    result = MOD["transfer"](proc, port, size, expected, 0)
                    self.assertEqual(result["outcome"], "complete", result)
                    self.assertTrue(result["integrity_ok"], result)
                    status, headers, body = MOD["request"](
                        port, "GET", "/payload", {"Range": "bytes=3145728-6291455"})
                    self.assertEqual(status, 206)
                    self.assertEqual(headers["content-range"], f"bytes 3145728-6291455/{size}")
                    with file.open("rb") as f:
                        f.seek(3145728)
                        self.assertEqual(hashlib.sha256(body).digest(), hashlib.sha256(f.read(3145728)).digest())
                self.assertTrue(heaptrc_report_clean(read_heaptrc(directory / "heaptrc.log")),
                                read_heaptrc(directory / "heaptrc.log"))
