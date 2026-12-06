"""Native SOA over loopback; server lifetime owned by this runner."""
import concurrent.futures
import contextlib
import os
import selectors
import socket
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

from external_support import heaptrc_report_clean, read_heaptrc
from test_lab23f_backup import ROOT, native, field, require

LAB = "25-interface-soa"
DEBUG = ROOT / "build/labs" / LAB / LAB
RELEASE = ROOT / "build/benchmarks" / LAB / LAB


@contextlib.contextmanager
def server(binary, directory, mode, debug=False):
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    env = os.environ.copy()
    heap = directory / "server.heap"
    if debug:
        env["HEAPTRC"] = "log=" + str(heap)
    child = subprocess.Popen([str(binary), "serve", str(port), mode],
                             cwd=directory, stdin=subprocess.PIPE,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env)
    output = b""
    try:
        with selectors.DefaultSelector() as sel:
            sel.register(child.stdout, selectors.EVENT_READ)
            deadline = time.monotonic() + 30
            while b"READY Lab 25" not in output.splitlines():
                remaining = deadline - time.monotonic()
                require(remaining > 0 and sel.select(remaining), "SOA readiness timeout")
                chunk = os.read(child.stdout.fileno(), 4096)
                require(bool(chunk), f"Server exited: {output!r}")
                output += chunk
        yield port
        tail, _ = child.communicate(input=b"stop\n", timeout=30)
        output += tail
        require(child.returncode == 0 and b"PASS Lab 25" in output.splitlines(),
                f"Server shutdown failure: {output!r}")
        if debug:
            require(heaptrc_report_clean(read_heaptrc(heap)), "Server HeapTrc failure")
    finally:
        if child.poll() is None:
            child.kill()
            tail, _ = child.communicate(timeout=10)
            output += tail
        (directory / "server.log").write_bytes(output)
        child.stdin.close()
        child.stdout.close()


def bench(binary, directory, mode, n, debug=False):
    if mode == "direct":
        log = native(binary, directory, ("direct", n), "client", debug)
    else:
        with server(binary, directory, mode, debug) as port:
            log = native(binary, directory, ("bench", port, mode, n), "client", debug)
    require("PASS Lab 25" in log.splitlines(), "Missing completion")
    require(int(field(log, "CALLS")) == n, "Count mismatch")
    checksum = int(field(log, "CHECKSUM"))
    require(checksum == n*(n+1)//2+7*n, "Checksum mismatch")
    elapsed = int(field(log, "ELAPSED_US"))
    require(elapsed >= 0, "Invalid time")
    return dict(mode=mode, calls=n, checksum=checksum, elapsed_us=elapsed)


class Lab25SoaTests(unittest.TestCase):
    def test_remote_contract_and_lifetimes(self):
        for mode in ("single", "shared"):
            with self.subTest(mode=mode), tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
                directory = Path(tmp)
                with server(DEBUG, directory, mode, True) as port:
                    log = native(DEBUG, directory, ("verify", port, mode), "verify", True)
                    require("VERIFY_OK" in log.splitlines(), "Remote contract failed")

    def test_shared_concurrent_clients(self):
        with tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
            directory = Path(tmp)
            with server(DEBUG, directory, "shared", True) as port:
                def run(i):
                    log = native(DEBUG, directory, ("count", port, "shared", 100),
                                 f"client-{i}", True)
                    return [int(line.split()[1]) for line in log.splitlines()
                            if line.startswith("COUNT ")]
                with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
                    results = list(pool.map(run, range(4)))
                self.assertEqual(sorted(x for batch in results for x in batch),
                                 list(range(1,401)))

    def test_benchmark_checksums(self):
        for mode in ("direct", "single", "shared"):
            with self.subTest(mode=mode), tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
                bench(DEBUG, Path(tmp), mode, 101, True)


if __name__ == "__main__":
    unittest.main()
