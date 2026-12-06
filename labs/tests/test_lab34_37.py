"""Oracle indipendente, fixture locali e benchmark per il blocco 34-37.

Nessuna dipendenza Python esterna, nessuna rete oltre loopback.
I tempi misurati non sono SLA; ogni caso verifica anche il risultato.
"""
import base64
import collections
import concurrent.futures
import contextlib
import hashlib
import http.server
import json
import os
import re
import socket
import sqlite3
import struct
import subprocess
import tempfile
import threading
import time
import unittest
from pathlib import Path

from external_support import heaptrc_report_clean, read_heaptrc
from test_lab23f_backup import ROOT, native, field, require
from test_lab33_tls import reserve_port

LABS = {34: "34-websocket-async", 35: "35-fts5",
        36: "36-openapi", 37: "37-resilience"}


def executable(lab, debug):
    name = LABS[lab]
    return ROOT / "build" / ("labs" if debug else "benchmarks") / name / name


@contextlib.contextmanager
def ws_server(binary, directory, threads, debug):
    port = reserve_port()
    log = directory / "server.log"
    heap = directory / "server.heap"
    env = os.environ.copy()
    if debug:
        env["HEAPTRC"] = "log=" + str(heap)
    result = {}
    with log.open("wb") as output:
        child = subprocess.Popen([str(binary), str(port), str(threads)],
                                 cwd=directory, env=env, stdin=subprocess.PIPE,
                                 stdout=output, stderr=subprocess.STDOUT)
        try:
            deadline = time.monotonic() + 20
            while True:
                text = log.read_text(errors="replace")
                require(child.poll() is None and time.monotonic() < deadline,
                        "Server not ready: " + text[-3000:])
                if "READY Lab 34" in text.splitlines():
                    break
                time.sleep(.01)
            yield port, result
        finally:
            if child.poll() is None:
                try:
                    child.stdin.write(b"stop\n")
                    child.stdin.flush()
                    child.wait(timeout=20)
                except (BrokenPipeError, subprocess.TimeoutExpired):
                    child.kill()
                    child.wait(timeout=10)
            child.stdin.close()
            text = log.read_text(errors="replace")
            require(child.returncode == 0 and "PASS Lab 34" in text.splitlines(),
                    "Server shutdown: " + text[-3000:])
            result["frames"] = int(field(text, "FRAMES"))
            result["payload_bytes"] = int(field(text, "BYTES"))
            if debug:
                require(heaptrc_report_clean(read_heaptrc(heap)), "WebSocket HeapTrc")


def ws_handshake(sock, stream, port, path="/echo", protocol="lab34"):
    key = base64.b64encode(os.urandom(16)).decode()
    req = ("GET " + path + " HTTP/1.1\r\nHost: 127.0.0.1:" + str(port) +
           "\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
           "Sec-WebSocket-Version: 13\r\nSec-WebSocket-Key: " + key +
           "\r\nSec-WebSocket-Protocol: " + protocol + "\r\n\r\n")
    sock.sendall(req.encode("ascii"))
    status = stream.readline(8192)
    require(status.startswith(b"HTTP/1."), "Invalid HTTP upgrade status")
    headers = {}
    for _ in range(64):
        line = stream.readline(8192)
        if line == b"\r\n":
            break
        require(b":" in line, "Malformed upgrade header")
        k, v = line.split(b":", 1)
        headers[k.strip().lower()] = v.strip()
    else:
        raise AssertionError("Too many headers")
    if int(status.split()[1]) == 101:
        expected = base64.b64encode(hashlib.sha1(
            (key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()).digest())
        require(headers.get(b"sec-websocket-accept") == expected, "Handshake digest")
        require(headers.get(b"sec-websocket-protocol") == protocol.encode(),
                "Subprotocol negotiation")
        require(headers.get(b"upgrade", b"").lower() == b"websocket", "Upgrade")
    return int(status.split()[1])


def send_frame(sock, opcode, payload):
    n = len(payload)
    key = os.urandom(4)
    if n < 126:
        header = bytes((0x80 | opcode, 0x80 | n))
    elif n < 65536:
        header = bytes((0x80 | opcode, 0x80 | 126)) + struct.pack("!H", n)
    else:
        header = bytes((0x80 | opcode, 0x80 | 127)) + struct.pack("!Q", n)
    # XOR standard RFC6455; nessuna libreria WebSocket condivisa col server.
    masked = bytes(v ^ key[i & 3] for i, v in enumerate(payload))
    sock.sendall(header + key + masked)


def recv_exact(stream, n):
    data = stream.read(n)
    require(len(data) == n, "Truncated WebSocket frame")
    return data


def recv_frame(sock, stream):
    while True:
        a, b = recv_exact(stream, 2)
        require(a & 0xf0 == 0x80 and not b & 0x80, "Unexpected flags/fragment/mask")
        opcode, n = a & 15, b & 127
        if n == 126:
            n = struct.unpack("!H", recv_exact(stream, 2))[0]
        elif n == 127:
            n = struct.unpack("!Q", recv_exact(stream, 8))[0]
        require(n <= 65536, "Response exceeds fixture budget")
        data = recv_exact(stream, n)
        if opcode == 9:
            send_frame(sock, 10, data)
        else:
            return opcode, data


def ws_client(port, client, mode, n, messages, window):
    opcode = 1 if mode == "text" else 2
    with socket.create_connection(("127.0.0.1", port), timeout=10) as sock:
        sock.settimeout(10)
        with sock.makefile("rb") as stream:
            require(ws_handshake(sock, stream, port) == 101, "Upgrade rejected")
            for offset in range(0, messages, window):
                expected = []
                for sequence in range(offset, min(offset + window, messages)):
                    prefix = ("%04d:%08d:" % (client, sequence)).encode()
                    if mode == "text":
                        data = (prefix + b"xyz" * n)[:n]
                    else:
                        data = (prefix + bytes(range(256)) * (n // 256 + 1))[:n]
                    send_frame(sock, opcode, data)
                    expected.append(data)
                for data in expected:
                    require(recv_frame(sock, stream) == (opcode, data),
                            "WebSocket echo/order/isolation mismatch")
            send_frame(sock, 8, struct.pack("!H", 1000))
            require(recv_frame(sock, stream)[0] == 8, "Close handshake")


def ws_case(binary, directory, mode, n, clients, window, messages=16, debug=False):
    directory.mkdir(parents=True, exist_ok=True)
    with ws_server(binary, directory, 4, debug) as (port, result):
        start = time.perf_counter_ns()
        with concurrent.futures.ThreadPoolExecutor(max_workers=clients) as pool:
            tasks = [pool.submit(ws_client, port, i, mode, n, messages, window)
                     for i in range(clients)]
            for task in tasks:
                task.result(timeout=60)
        elapsed = (time.perf_counter_ns() - start) / 1000
    total = clients * messages
    require(result == {"frames": total, "payload_bytes": total * n},
            "Native counters differ from client oracle")
    return dict(mode=mode, size=n, clients=clients, window=window, messages=messages,
                elapsed_us=elapsed, frames=total, payload_bytes=total*n,
                messages_per_second=total*1e6/max(elapsed, 1))


def body(i):
    return "alpha beta cafe" if i % 10 == 0 else (
        "alpha gamma" if i % 10 == 1 else "omega delta")


def fts_case(binary, directory, mode, n, reps=5, debug=False):
    directory.mkdir(parents=True, exist_ok=True)
    log = native(binary, directory, (mode, n, reps), "run", debug)
    require("PASS Lab 35" in log.splitlines(), "Missing native PASS")
    expected = {i: body(i) for i in range(1, n+1)}
    if mode == "mutation":
        expected[1] = "omega delta"
        del expected[10]
        expected[n+1] = "alpha beta"
    ids = [i for i, value in expected.items()
           if ("alpha beta" in value if mode == "phrase" else "alpha" in value)]
    path = directory / "fixture.db"
    require(path.is_file(), "Native fixture missing")
    # SQLite Python e fixture matematica indipendenti dal binding Pascal.
    db = sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)
    try:
        require(db.execute("PRAGMA integrity_check").fetchall() == [("ok",)],
                "SQLite integrity")
        key = "id" if mode == "like" else "rowid"
        require(db.execute(f"SELECT {key},body FROM docs ORDER BY {key}").fetchall()
                == sorted(expected.items()), "Corpus drift")
        if mode == "like":
            sql, term = "SELECT id FROM docs WHERE body LIKE ? ORDER BY id", "%alpha%"
        else:
            sql = "SELECT rowid FROM docs WHERE docs MATCH ? ORDER BY rowid"
            term = {"prefix": "alp*", "phrase": '"alpha beta"'}.get(mode, "alpha")
        require(db.execute(sql, (term,)).fetchall() == [(i,) for i in ids],
                "Independent query row identity mismatch")
    finally:
        db.close()
    require(int(field(log, "COUNT")) == len(ids)*reps, "Native result count")
    require(int(field(log, "SUM")) == sum(ids)*reps, "Native identity checksum")
    row = dict(mode=mode, size=n, queries=reps, count=len(ids)*reps,
               checksum=sum(ids)*reps, build_us=int(field(log, "BUILD_US")),
               query_us=int(field(log, "QUERY_US")), database_bytes=path.stat().st_size)
    # Nessun database nei report: corpus riproducibile, hash dei risultati.
    path.unlink()
    return row


SPEC = {
    "openapi": "3.0.3",
    "info": {"title": "Lab36 fixture", "version": "1.0.0"},
    "servers": [{"url": "http://127.0.0.1:18000"}],
    "paths": {"/v1/sample": {"get": {"operationId": "GetSample",
        "responses": {"200": {"description": "Success", "content": {
            "application/json": {"schema": {"$ref": "#/components/schemas/Sample"}}}},
            "404": {"description": "Not found"}}}}},
    "components": {"schemas": {"Sample": {"type": "object",
        "required": ["id", "name"], "properties": {
            "id": {"type": "integer", "format": "int32"},
            "name": {"type": "string"}}}}}
}
BODY = b'{"id":7,"name":"fixture"}'


def compile_generated(directory, source):
    """Compila la unit generata (non la esegue), con lo stesso pin e path."""
    fpc = os.environ.get("FPC_BIN", "fpc")
    mormot = Path(os.environ["MORMOT_DIR"])
    src = mormot / "src"
    units = directory / "compiled"
    units.mkdir()
    args = [fpc, "-MDelphi", "-O1", "-Tlinux", "-Px86_64", "-Se10",
            "-FU"+str(units), "-FE"+str(units),
            "-Fl"+str(mormot/"static/x86_64-linux")]
    args += ["-Fi"+str(p) for p in (src, src/"core", src/"net")]
    args += ["-Fu"+str(src/p) for p in
             ("app","core","crypt","db","lib","net","orm","rest","soa","script","misc")]
    with (directory/"generated-build.log").open("w") as log:
        result = subprocess.run([*args, str(source)], cwd=directory, stdout=log,
                                stderr=subprocess.STDOUT, timeout=180)
    require(result.returncode == 0, "Generated unit compilation:\n" +
            (directory/"generated-build.log").read_text(errors="replace")[-10000:])
    require(any(units.glob("lab36.api.ppu")), "Generated unit not compiled")


def generation_case(binary, directory, n, debug=False, compile_unit=False):
    directory.mkdir(parents=True, exist_ok=True)
    spec = json.dumps(SPEC, sort_keys=True).encode()
    (directory/"fixture.json").write_bytes(spec)
    log = native(binary, directory, ("generate", n), "run", debug)
    require("PASS Lab 36" in log.splitlines(), "Missing native PASS")
    source = directory/"lab36.api.pas"
    require(source.is_file(), "Missing generated single unit")
    generated = source.read_bytes()
    text = generated.decode(errors="strict").lower()
    require("unit lab36.api" in text and "getsample" in text and "/v1/sample" in text,
            "Generated operation absent")
    if compile_unit:
        compile_generated(directory, source)
    return dict(mode="generate", size=n, generate_us=int(field(log, "GENERATE_US")),
                source_bytes=len(generated), spec_sha256=hashlib.sha256(spec).hexdigest(),
                generated_sha256=hashlib.sha256(generated).hexdigest())


class Provider(http.server.ThreadingHTTPServer):
    daemon_threads = True
    def __init__(self):
        self.counts = collections.Counter()
        self.lock = threading.Lock()
        super().__init__(("127.0.0.1", 0), ProviderHandler)


class ProviderHandler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def handle_method(self):
        with self.server.lock:
            key = (self.command, self.path)
            self.server.counts[key] += 1
            attempt = self.server.counts[key]
        status, body = 200, BODY
        if self.path.startswith("/retry/"):
            if attempt < 3:
                status, body = 503, b""
        elif self.path in ("/fail", "/post"):
            status, body = 503, b""
        elif self.path in ("/missing", "/v1/missing"):
            status, body = 404, b""
        elif self.path == "/v1/redirect":
            status, body = 302, b""
        elif self.path == "/slow":
            time.sleep(.5)
        elif self.path not in ("/ok", "/v1/sample"):
            status, body = 400, b""
        try:
            self.send_response(status)
            if status == 302:
                self.send_header("Location", "/v1/sample")
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Connection", "close")
            self.end_headers()
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass
        self.close_connection = True

    do_GET = handle_method
    do_POST = handle_method


@contextlib.contextmanager
def provider():
    server = Provider()
    thread = threading.Thread(target=server.serve_forever, kwargs={"poll_interval": .02},
                              daemon=True)
    thread.start()
    try:
        yield server
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=5)
        require(not thread.is_alive(), "Provider shutdown")


def http_case(binary, directory, mode, n, debug=False):
    directory.mkdir(parents=True, exist_ok=True)
    if mode == "generate":
        return generation_case(binary, directory, n, debug)
    with provider() as server:
        log = native(binary, directory, (mode, server.server_port, n), "run", debug)
        expected_path = {"get": "/v1/sample", "missing": "/v1/missing",
                         "redirect": "/v1/redirect"}[mode]
        require(server.counts == {("GET", expected_path): n},
                "Unexpected provider requests/redirect")
    require("PASS Lab 36" in log.splitlines(), "Missing native PASS")
    status = {"get": 200, "missing": 404, "redirect": 302}[mode]
    require(int(field(log, "STATUS")) == status and int(field(log, "COUNT")) == n,
            "Native status/count")
    size = n*len(BODY) if mode == "get" else 0
    require(int(field(log, "BYTES")) == size, "Native body length")
    return dict(mode=mode, size=n, request_us=int(field(log, "REQUEST_US")),
                status=status, requests=n, payload_bytes=size)


def resilience_case(binary, directory, mode, n, debug=False):
    directory.mkdir(parents=True, exist_ok=True)
    with provider() as server:
        log = native(binary, directory, (mode, server.server_port, n), "run", debug)
        expected = {
            "success": {("GET", "/ok"): n},
            "retry": {("GET", "/retry/"+str(i)): 3 for i in range(1, n+1)},
            "post": {("POST", "/post"): n},
            "timeout": {("GET", "/slow"): n},
            "circuit": {("GET", "/fail"): 2*n, ("GET", "/ok"): n},
            "reopen": {("GET", "/fail"): 3*n, ("GET", "/ok"): n},
            "terminal": {("GET", "/missing"): n}
        }[mode]
        require(server.counts == expected, f"Provider actual={server.counts}, expected={expected}")
    require("PASS Lab 37" in log.splitlines(), "Missing native PASS")
    attempts = sum(expected.values())
    accepted = n if mode in ("success","retry","circuit","reopen") else 0
    blocked = (2 if mode == "circuit" else 3 if mode == "reopen" else 0)*n
    for key, value in (("ATTEMPTS", attempts), ("ACCEPTED", accepted), ("BLOCKED", blocked)):
        require(int(field(log, key)) == value, "Native "+key)
    return dict(mode=mode, size=n, elapsed_us=int(field(log, "ELAPSED_US")),
                attempts=attempts, accepted=accepted, blocked=blocked,
                provider_requests=attempts)


class Lab34Tests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.directory = Path(self.tmp.name)
        self.binary = executable(34, True)

    def test_text(self):
        ws_case(self.binary, self.directory, "text", 64, 1, 1, 4, True)

    def test_binary_burst(self):
        ws_case(self.binary, self.directory, "binary", 65536, 1, 4, 8, True)

    def test_parallel_connections(self):
        ws_case(self.binary, self.directory, "text", 4096, 4, 4, 8, True)

    def test_wrong_uri(self):
        with ws_server(self.binary, self.directory, 4, True) as (port, result):
            with socket.create_connection(("127.0.0.1", port), timeout=10) as sock:
                with sock.makefile("rb") as stream:
                    require(ws_handshake(sock, stream, port, "/wrong") != 101,
                            "Wrong URI accepted")
        self.assertEqual(result, {"frames": 0, "payload_bytes": 0})


class Lab35Tests(unittest.TestCase):
    def case(self, mode):
        with tempfile.TemporaryDirectory() as tmp:
            fts_case(executable(35, True), Path(tmp), mode, 1000, 2, True)

    def test_match(self): self.case("match")
    def test_like(self): self.case("like")
    def test_prefix(self): self.case("prefix")
    def test_phrase(self): self.case("phrase")
    def test_mutation(self): self.case("mutation")


class Lab36Tests(unittest.TestCase):
    def test_generate_and_compile(self):
        with tempfile.TemporaryDirectory() as tmp:
            generation_case(executable(36, True), Path(tmp), 2, True, True)

    def case(self, mode):
        with tempfile.TemporaryDirectory() as tmp:
            http_case(executable(36, True), Path(tmp), mode, 3, True)

    def test_get(self): self.case("get")
    def test_missing(self): self.case("missing")
    def test_no_redirect(self): self.case("redirect")


class Lab37Tests(unittest.TestCase):
    def case(self, mode):
        with tempfile.TemporaryDirectory() as tmp:
            resilience_case(executable(37, True), Path(tmp), mode, 2, True)

    def test_success(self): self.case("success")
    def test_retry(self): self.case("retry")
    def test_post_no_replay(self): self.case("post")
    def test_timeout(self): self.case("timeout")
    def test_circuit(self): self.case("circuit")
    def test_reopen(self): self.case("reopen")
    def test_terminal(self): self.case("terminal")
