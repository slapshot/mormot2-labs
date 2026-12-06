"""Processi nativi separati: callback confermate, attese bounded e cleanup."""
import contextlib
import os
import re
import selectors
import socket
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

from external_support import heaptrc_report_clean, read_heaptrc
from test_lab23f_backup import ROOT, native, field, require

LAB = "26-observer-websocket"
DEBUG = ROOT / "build/labs" / LAB / LAB
RELEASE = ROOT / "build/benchmarks" / LAB / LAB


class Child:
    """Possiede solo il proprio PID; conserva il log anche in caso di errore."""

    def __init__(self, binary, directory, args, label, debug):
        self.log = directory / (label + ".log")
        self.heap = directory / (label + ".heap")
        self.debug = debug
        self.output = b""
        self.pending = b""
        env = os.environ.copy()
        if debug:
            env["HEAPTRC"] = "log=" + str(self.heap)
        self.process = subprocess.Popen([str(binary), *map(str, args)], cwd=directory,
                                        stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                        stderr=subprocess.STDOUT, env=env)

    def line(self, prefix):
        # Non mescolare readline buffered con select sul file descriptor.
        deadline = time.monotonic() + 30
        with selectors.DefaultSelector() as sel:
            sel.register(self.process.stdout, selectors.EVENT_READ)
            while True:
                while b"\n" in self.pending:
                    line, self.pending = self.pending.split(b"\n", 1)
                    line = line.decode(errors="replace").rstrip("\r")
                    if line.startswith(prefix):
                        return line
                    require(not line.startswith("FAIL "), line)
                remaining = deadline - time.monotonic()
                require(remaining > 0 and sel.select(remaining),
                        f"Timeout waiting for {prefix}: {self.output!r}")
                chunk = os.read(self.process.stdout.fileno(), 4096)
                require(bool(chunk), f"Child ended: {self.output!r}")
                self.output += chunk
                self.pending += chunk

    def command(self, value):
        self.process.stdin.write((value+"\n").encode())
        self.process.stdin.flush()

    def finish(self):
        self.command("stop")
        tail, _ = self.process.communicate(timeout=30)
        self.output += tail
        require(self.process.returncode == 0 and b"PASS Lab 26" in self.output.splitlines(),
                f"Shutdown failure: {self.output!r}")
        if self.debug:
            heap = read_heaptrc(self.heap)
            require(heaptrc_report_clean(heap), f"HeapTrc failure: {heap}")

    def kill(self):
        # SIGKILL: nessuna finalizzazione o attestazione HeapTrc sul processo ucciso.
        if self.process.poll() is None:
            self.process.kill()
        tail, _ = self.process.communicate(timeout=10)
        self.output += tail

    def close(self):
        try:
            if self.process.poll() is None:
                self.kill()
        finally:
            self.log.write_bytes(self.output)
            self.process.stdin.close()
            self.process.stdout.close()


@contextlib.contextmanager
def serving(binary, directory, debug=False):
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    child = Child(binary, directory, ("serve", port), "server", debug)
    try:
        child.line("READY Lab 26")
        yield port
        child.finish()
    finally:
        child.close()


@contextlib.contextmanager
def listening(binary, directory, port, label, debug=False):
    child = Child(binary, directory, ("listen", port), label, debug)
    try:
        token = int(child.line("SUBSCRIBED ").split()[1])
        require(token > 0, "Invalid token")
        yield child
        if child.process.poll() is None:
            child.finish()
        else:
            require(child.process.returncode == -9, "Unexpected listener exit")
    finally:
        child.close()


def count(binary, directory, port, expected, label, debug=False):
    log = native(binary, directory, ("count", port, expected), label, debug)
    require(field(log, "SUBSCRIBERS") == str(expected), "Count mismatch")
    require("PASS Lab 26" in log.splitlines(), "Missing count completion")


def publish(binary, directory, port, n, subscribers, debug=False):
    log = native(binary, directory, ("publish", port, n, subscribers), "publisher", debug)
    require("PASS Lab 26" in log.splitlines(), "Missing publish completion")
    require(int(field(log, "EVENTS")) == n, "Event count mismatch")
    require(int(field(log, "ACKS")) == n*subscribers, "Acknowledgement mismatch")
    elapsed = int(field(log, "ELAPSED_US"))
    require(elapsed >= 0, "Invalid elapsed time")
    return dict(events=n, subscribers=subscribers, acks=n*subscribers, elapsed_us=elapsed)


def fanout(binary, directory, subscribers, n, debug=False):
    with serving(binary, directory, debug) as port:
        with contextlib.ExitStack() as stack:
            listeners = [stack.enter_context(listening(binary, directory, port,
                         f"listener-{i}", debug)) for i in range(subscribers)]
            result = publish(binary, directory, port, n, subscribers, debug)
            for listener in listeners:
                listener.command("snapshot")
                require(listener.line("RECEIVED ") == f"RECEIVED {n} {n*(n+1)//2}",
                        "Subscriber oracle mismatch")
        count(binary, directory, port, 0, "after-unsubscribe", debug)
    return result


class Lab26Events(unittest.TestCase):
    def test_websocket_fanout_and_explicit_unsubscribe(self):
        with tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
            fanout(DEBUG, Path(tmp), 2, 101, True)

    def test_callback_release_and_abrupt_disconnect(self):
        with tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
            directory = Path(tmp)
            with serving(DEBUG, directory, True) as port:
                with listening(DEBUG, directory, port, "healthy", True) as healthy:
                    with listening(DEBUG, directory, port, "released", True) as released:
                        count(DEBUG, directory, port, 2, "before-release", True)
                        released.command("release")
                        released.line("RELEASED")
                        count(DEBUG, directory, port, 1, "after-release", True)
                    with listening(DEBUG, directory, port, "killed", True) as killed:
                        count(DEBUG, directory, port, 2, "before-kill", True)
                        killed.kill()
                        count(DEBUG, directory, port, 1, "after-kill", True)
                    publish(DEBUG, directory, port, 7, 1, True)
                    healthy.command("snapshot")
                    require(healthy.line("RECEIVED ") == "RECEIVED 7 28",
                            "Healthy subscriber lost events")
                count(DEBUG, directory, port, 0, "after-all", True)


if __name__ == "__main__":
    unittest.main()
