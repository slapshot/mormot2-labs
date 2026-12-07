"""Independent wire oracle for Lab 44; loopback, no third-party dependency."""
import contextlib
import json
import select
import socket
import struct
import subprocess
import tempfile
import time
import unittest
import urllib.error
import urllib.parse
import urllib.request

from external_support import ROOT, binary_path, heaptrc_environment, read_heaptrc, heaptrc_report_clean
from test_lab33_tls import reserve_port
from test_lab34_37 import ws_handshake, recv_frame, send_frame


@contextlib.contextmanager
def room_server():
    port = reserve_port()
    evidence = ROOT / "build" / "evidence" / "LAB44-DESKTOP"
    evidence.mkdir(parents=True, exist_ok=True)
    from pathlib import Path
    directory = Path(tempfile.mkdtemp(prefix="wire-", dir=evidence))
    log = directory / "server.log"
    heap = directory / "server.heap"
    room = ROOT / "labs" / "mvc-control-room"
    with log.open("wb") as output:
        child = subprocess.Popen(
            [str(binary_path("mvc-control-room")), str(port),
             str(room / "views"), str(room / "public")],
            stdin=subprocess.PIPE, stdout=output, stderr=subprocess.STDOUT,
            cwd=directory, env=heaptrc_environment(heap))
        try:
            deadline = time.monotonic() + 15
            while "READY mvc-control-room" not in log.read_text(errors="replace"):
                if child.poll() is not None or time.monotonic() > deadline:
                    raise AssertionError(log.read_text(errors="replace")[-4000:])
                time.sleep(.02)  # process readiness only; not application polling
            yield port
        finally:
            if child.poll() is None:
                try:
                    child.stdin.write(b"\n")
                    child.stdin.flush()
                    child.wait(timeout=15)
                except (BrokenPipeError, subprocess.TimeoutExpired):
                    child.kill()
                    child.wait(timeout=10)
            child.stdin.close()
            if child.returncode != 0:
                raise AssertionError("Server shutdown: " + log.read_text(errors="replace")[-4000:])
            if not heaptrc_report_clean(read_heaptrc(heap)):
                raise AssertionError("Server HeapTrc not clean: " + str(heap))


@contextlib.contextmanager
def subscriber(port):
    with socket.create_connection(("127.0.0.1", port), timeout=3) as sock:
        with sock.makefile("rb", buffering=0) as stream:
            if ws_handshake(sock, stream, port, "/labroom/events", "control-room.v1") != 101:
                raise AssertionError("Upgrade rejected")
            yield sock, stream
            send_frame(sock, 8, struct.pack("!H", 1000))
            if recv_frame(sock, stream)[0] != 8:
                raise AssertionError("Close handshake failed")


def request(port, path, body=None):
    data = None if body is None else urllib.parse.urlencode(body).encode()
    req = urllib.request.Request("http://127.0.0.1:" + str(port) + path, data=data)
    if body is not None:
        req.add_header("Content-Type", "application/x-www-form-urlencoded")
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    try:
        with opener.open(req, timeout=3) as response:
            return response.status, json.loads(response.read())
    except urllib.error.HTTPError as error:
        return error.code, None


class PushWireTests(unittest.TestCase):
    def assert_event(self, client, rev):
        opcode, payload = recv_frame(*client)
        self.assertEqual(opcode, 1)
        self.assertEqual(json.loads(payload), {"type": "control-room.changed", "revision": rev})

    def assert_silent(self, *clients):
        ready, _, _ = select.select([c[0] for c in clients], [], [], .25)
        self.assertEqual(ready, [], "Unexpected notification or disconnect")

    def snapshot(self, port):
        status, payload = request(port, "/labroom/ui/default/json")
        self.assertEqual(status, 200)
        return payload["Scope"]

    def change(self, port, asset, health, status=200):
        result, _ = request(port, "/labroom/change", {"asset": asset, "health": health})
        self.assertEqual(result, status)

    def test_broadcast_and_resubscribe(self):
        with room_server() as port:
            with subscriber(port) as first, subscriber(port) as second:
                self.assertEqual(self.snapshot(port)["Revision"], 1)
                self.change(port, "demo-router", "Unhealthy")
                self.assert_event(first, 2)
                self.assert_event(second, 2)
                self.assertEqual(self.snapshot(port)["RouterHealth"], "Unhealthy")
                self.change(port, "demo-router", "Unhealthy")
                self.change(port, "missing", "Healthy", 400)
                self.change(port, "demo-api", "invalid", 400)
                self.assert_silent(first, second)
                self.assertEqual(self.snapshot(port)["Revision"], 2)
            # No subscribers must not affect authoritative commands.
            self.change(port, "demo-api", "Unhealthy")
            with subscriber(port) as third:
                self.assertEqual(self.snapshot(port)["Revision"], 3)
                self.change(port, "demo-router", "Healthy")
                self.assert_event(third, 4)
                scope = self.snapshot(port)
                self.assertEqual(scope["RouterHealth"], "Healthy")
                self.assertEqual(scope["ApiHealth"], "Unhealthy")
                self.assertEqual(scope["RouterLiveness"], "Alive")


if __name__ == "__main__":
    unittest.main()
