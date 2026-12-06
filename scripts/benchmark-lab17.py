#!/usr/bin/env python3
"""Esperimento loopback: file statici e backpressure, solo libreria standard."""
import argparse
import hashlib
import http.client
import json
import os
from pathlib import Path
import socket
import statistics
import subprocess
import tempfile
import time
from contextlib import contextmanager
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[1]
LAB = "17-http-streaming"
BLOCK = 65536
SIZE = 32 * 1024 * 1024


def fixture(path, size=SIZE):
    # Pattern deterministico, non sparso; niente file personali o video reali.
    pattern = hashlib.shake_256(b"mormot-lab17").digest(BLOCK)
    h = hashlib.sha256()
    with path.open("wb") as f:
        for offset in range(0, size, BLOCK):
            data = pattern[:min(BLOCK, size - offset)]
            f.write(data)
            h.update(data)
    return h.hexdigest()


@contextmanager
def server(binary, directory, transport, payload, debug=False):
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    logpath = directory / "server.log"
    heap = directory / "heaptrc.log"
    env = dict(os.environ)
    if debug:
        env["HEAPTRC"] = f"log={heap}"
    with logpath.open("wb") as log:
        proc = subprocess.Popen([str(binary), str(port), transport, str(payload)],
                                cwd=directory, env=env, stdin=subprocess.PIPE,
                                stdout=log, stderr=subprocess.STDOUT)
        try:
            deadline = time.monotonic() + 15
            ready = f"READY lab17 127.0.0.1:{port} transport={transport}".encode()
            while time.monotonic() < deadline:
                if proc.poll() is not None:
                    raise RuntimeError(f"Server terminato: {logpath}")
                if ready in logpath.read_bytes():
                    break
                time.sleep(.03)
            else:
                raise RuntimeError(f"Timeout avvio: {logpath}")
            yield proc, port
        finally:
            if proc.poll() is None:
                try:
                    proc.stdin.write(b"\n")
                    proc.stdin.flush()
                except BrokenPipeError:
                    pass
                try:
                    proc.wait(timeout=15)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()
            proc.stdin.close()
            if proc.returncode != 0:
                raise RuntimeError(f"Shutdown non pulito ({proc.returncode}): {logpath}")


def request(port, method, path, headers=None):
    conn = http.client.HTTPConnection("127.0.0.1", port, timeout=3)
    try:
        conn.request(method, path, headers=headers or {})
        res = conn.getresponse()
        return res.status, dict((k.lower(), v) for k, v in res.getheaders()), res.read()
    finally:
        conn.close()


def health(port):
    start = time.monotonic()
    try:
        status, _, body = request(port, "GET", "/health")
    except (OSError, http.client.HTTPException) as exc:
        raise RuntimeError("Health non raggiungibile durante il trasferimento") from exc
    if status != 200 or json.loads(body) != {"status": "ok"}:
        raise RuntimeError("Health non valido")
    return (time.monotonic() - start) * 1000


def sample(pid):
    status = Path(f"/proc/{pid}/status").read_text()
    fields = dict(line.split(":", 1) for line in status.splitlines() if ":" in line)
    stat = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
    return (int(fields["VmRSS"].split()[0]), int(fields["Threads"]),
            int(stat[11]) + int(stat[12]))


def transfer(proc, port, size, expected, pause):
    # Impostare SO_RCVBUF prima della connect limita la finestra TCP.
    # Non garantisce da solo quando il buffer del server si saturi.
    timings = []
    samples = [sample(proc.pid)]
    count = 0
    h = hashlib.sha256()
    started = time.monotonic()
    outcome = "complete"
    detail = None
    with socket.socket() as sock:
        if pause:
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, BLOCK)
        sock.settimeout(3)
        sock.connect(("127.0.0.1", port))
        sock.sendall(b"GET /payload HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
        response = http.client.HTTPResponse(sock)
        try:
            response.begin()
            if response.status != 200 or int(response.getheader("Content-Length", "-1")) != size:
                raise RuntimeError("Contratto file non valido")
            initial = response.read(BLOCK)
            h.update(initial)
            count += len(initial)
            # Nessuna lettura del body durante la pausa; health su altre connessioni.
            until = time.monotonic() + pause
            while time.monotonic() < until:
                timings.append(health(port))
                samples.append(sample(proc.pid))
                time.sleep(min(.25, max(0, until - time.monotonic())))
            deadline = time.monotonic() + 45
            while count < size:
                if time.monotonic() >= deadline:
                    outcome = "read_deadline"
                    break
                data = response.read(min(BLOCK, size - count))
                if not data:
                    outcome = "truncated"
                    break
                h.update(data)
                count += len(data)
                if count % (1024 * 1024) == 0:
                    samples.append(sample(proc.pid))
        except http.client.IncompleteRead as exc:
            h.update(exc.partial)
            count += len(exc.partial)
            outcome = "truncated"
            detail = str(exc)
        except (OSError, http.client.HTTPException) as exc:
            outcome = "client_error"
            detail = f"{type(exc).__name__}: {exc}"
        finally:
            response.close()
    # Una chiusura del client lento e' un risultato sperimentale, non un PASS
    # di integrita'. Crash del server e corruzione di dati restano errori.
    if count == size and h.hexdigest() != expected:
        raise RuntimeError("SHA256 del payload non corrisponde")
    if count != size and outcome == "complete":
        outcome = "truncated"
    after = health(port)
    samples.append(sample(proc.pid))
    elapsed = time.monotonic() - started
    return {"outcome": outcome, "detail": detail, "bytes": count,
            "sha256": h.hexdigest(), "integrity_ok": count == size and h.hexdigest() == expected,
            "elapsed_s": round(elapsed, 3), "health_samples": len(timings),
            "health_median_ms": statistics.median(timings) if timings else None,
            "health_max_ms": max(timings) if timings else None,
            "health_after_ms": after, "rss_sampled_max_kib": max(s[0] for s in samples),
            "threads_sampled_max": max(s[1] for s in samples),
            "server_cpu_s": (samples[-1][2] - samples[0][2]) / os.sysconf("SC_CLK_TCK")}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pause", type=int, choices=range(1, 21), default=8)
    parser.add_argument("--repetitions", type=int, choices=range(1, 6), default=3)
    args = parser.parse_args()
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    if subprocess.check_output(["git", "status", "--porcelain", "--untracked-files=no"], cwd=ROOT, text=True).strip():
        parser.error("Modifiche tracciate: commit prima della prova")
    directory = ROOT / "build/lab17-results" / datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ")
    directory.mkdir(parents=True)
    print(f"Report: {directory}", flush=True)
    binary = ROOT / "build/benchmarks" / LAB / LAB
    env = dict(os.environ, LAB_BUILD_PROFILE="benchmark", LAB_MEMORY_MANAGER="rtl", LAB_FORCE_REBUILD="1")
    with (directory / "build.log").open("w") as f:
        subprocess.run(["bash", "scripts/build-labs.sh", LAB], cwd=ROOT, env=env,
                       stdout=f, stderr=subprocess.STDOUT, check=True)
    mm = Path(os.environ["MORMOT_DIR"])
    metadata = {"project": commit, "mormot": subprocess.check_output(["git", "-C", str(mm), "rev-parse", "HEAD"], text=True).strip(),
                "binary_sha256": hashlib.sha256(binary.read_bytes()).hexdigest(),
                "settings": vars(args), "size": SIZE, "kernel": os.uname().release,
                "cpu_count": len(os.sched_getaffinity(0)), "pool": 4, "allocator": "rtl"}
    with tempfile.TemporaryDirectory(prefix="mormot-lab17-") as tmp:
        payload = Path(tmp) / "payload.bin"
        expected = fixture(payload)
        metadata["payload_sha256"] = expected
        (directory / "metadata.json").write_text(json.dumps(metadata, indent=2) + "\n")
        for rep in range(1, args.repetitions + 1):
            transports = ("sync", "async") if rep % 2 else ("async", "sync")
            for transport in transports:
                for pause in (0, args.pause):
                    case = directory / f"{transport}-pause{pause}-r{rep}"
                    case.mkdir()
                    with server(binary, case, transport, payload) as (proc, port):
                        health(port)
                        row = transfer(proc, port, SIZE, expected, pause)
                        # Dopo il trasferimento il server deve ancora servire Range.
                        status, _, data = request(port, "GET", "/payload", {"Range": "bytes=123-456"})
                        with payload.open("rb") as f:
                            f.seek(123)
                            reference = f.read(334)
                        if status != 206 or data != reference:
                            raise RuntimeError("Range dopo trasferimento non valido")
                    row.update(transport=transport, pause_s=pause, repetition=rep)
                    with (directory / "runs.jsonl").open("a") as f:
                        f.write(json.dumps(row) + "\n")
                    print(json.dumps(row), flush=True)
                    if not pause and not row["integrity_ok"]:
                        raise RuntimeError("Trasferimento normale incompleto")
    print(f"Report: {directory}", flush=True)


if __name__ == "__main__":
    main()
