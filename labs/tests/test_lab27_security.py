"""Oracle per autenticazione nativa: solo processi e fixture del lab."""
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

LAB = "27-security"
DEBUG = ROOT / "build/labs" / LAB / LAB
RELEASE = ROOT / "build/benchmarks" / LAB / LAB


@contextlib.contextmanager
def server(binary, directory, debug=False):
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    env = os.environ.copy()
    heap = directory / "server.heap"
    if debug:
        env["HEAPTRC"] = "log=" + str(heap)
    child = subprocess.Popen([str(binary), "serve", str(port)],
                             cwd=directory, stdin=subprocess.PIPE,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env)
    output = b""
    try:
        with selectors.DefaultSelector() as sel:
            sel.register(child.stdout, selectors.EVENT_READ)
            deadline = time.monotonic() + 30
            while b"READY Lab 27" not in output.splitlines():
                remaining = deadline - time.monotonic()
                require(remaining > 0 and sel.select(remaining), "Security readiness timeout")
                chunk = os.read(child.stdout.fileno(), 4096)
                require(bool(chunk), f"Server exited: {output!r}")
                output += chunk
        yield port
        tail, _ = child.communicate(input=b"stop\n", timeout=30)
        output += tail
        require(child.returncode == 0 and b"PASS Lab 27" in output.splitlines(),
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


def verify(binary, directory, action, debug=False):
    with server(binary, directory, debug) as port:
        log = native(binary, directory, (action, port), action, debug)
    require(action.upper()+"_OK" in log.splitlines(), "Missing verification marker")
    require("PASS Lab 27" in log.splitlines(), "Missing completion")


def bench(binary, directory, n, debug=False):
    with server(binary, directory, debug) as port:
        log = native(binary, directory, ("bench", port, n), "client", debug)
    require("PASS Lab 27" in log.splitlines(), "Missing completion")
    require(int(field(log,"CALLS"))==n and int(field(log,"CHECKSUM"))==n,
            "Authenticated read oracle")
    login = int(field(log,"LOGIN_US"))
    elapsed = int(field(log,"ELAPSED_US"))
    require(login>0 and elapsed>0, "Invalid timing")
    return dict(calls=n,checksum=n,login_us=login,elapsed_us=elapsed)


class Lab27SecurityTests(unittest.TestCase):
    def test_credentials_and_anonymous_requests(self):
        with tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
            verify(DEBUG, Path(tmp), "credentials", True)

    def test_method_acl_and_no_unauthorized_mutation(self):
        with tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
            verify(DEBUG, Path(tmp), "roles", True)

    def test_session_close_and_relogin(self):
        with tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
            verify(DEBUG, Path(tmp), "logout", True)


if __name__ == "__main__":
    unittest.main()
