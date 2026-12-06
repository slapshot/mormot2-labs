"""Oracle esterno per crash di un processo sintetico, mai servizi reali."""
import json
import os
import re
import signal
import subprocess
import tempfile
import time
import unittest
from pathlib import Path
from external_support import heaptrc_report_clean, read_heaptrc
from test_lab23f_backup import ROOT, field, require

LAB = "29b3-log-crash"
DEBUG = ROOT / "build/labs" / LAB / LAB
RELEASE = ROOT / "build/benchmarks" / LAB / LAB
MODES = ("graceful", "buffered-small", "buffered-large", "manual",
         "forced", "auto-early", "auto-idle")
SEED = 8
EVENT = re.compile(rb"LAB29B3_EVENT=([1-9][0-9]*):" + b"x" * 64 + rb"$")


def snapshot(path):
    # Una riga finale senza LF e' un frammento, non un evento recuperato.
    # Non esportare il contenuto: potrebbe includere metadati nativi.
    data = path.read_bytes()
    lines = data.split(b"\n")
    partial = lines.pop()
    ids = []
    for line in lines:
        if b"LAB29B3_EVENT=" not in line:
            continue
        m = EVENT.search(line.rstrip(b"\r"))
        require(m is not None, "Malformed complete event")
        ids.append(int(m[1]))
    require(ids == list(range(1, len(ids) + 1)), "Gap, duplicate or order error")
    return ids, len(data), len(partial)


def scenario(binary, directory, mode, debug=False):
    require(mode in MODES, "Unknown mode")
    expected = SEED + (512 if mode == "buffered-large" else 32)
    with tempfile.TemporaryDirectory(dir=directory) as tmp:
        raw = Path(tmp)
        env = os.environ.copy()
        heap, stdout = raw / "run.heap", raw / "run.out"
        if debug:
            env["HEAPTRC"] = "log=" + str(heap)
        with stdout.open("wb") as out:
            child = subprocess.Popen([str(binary), mode], cwd=raw, env=env,
                stdin=subprocess.PIPE, stdout=out, stderr=subprocess.STDOUT)
            try:
                deadline = time.monotonic() + 15
                while True:
                    status = stdout.read_text()
                    require(child.poll() is None and time.monotonic() < deadline,
                            "No READY from child")
                    if "READY Lab 29B3" in status.splitlines():
                        break
                    time.sleep(.002)
                require(int(field(status, "ACK")) == expected, "ACK count mismatch")
                emit_us = int(field(status, "EMIT_US"))
                explicit_flush_us = int(field(status, "EXPLICIT_FLUSH_US"))
                require(min(emit_us, explicit_flush_us) >= 0, "Negative timing")
                start = time.monotonic_ns()
                logs = list(raw.glob("lab29b3-native*.log"))
                require(len(logs) == 1, "Native log missing")
                path = logs[0]
                initial, _, _ = snapshot(path)
                require(SEED <= len(initial) <= expected, "Checkpoint missing")
                before = initial
                if mode == "auto-idle":
                    deadline = time.monotonic() + 5
                    while len(before) < expected:
                        require(child.poll() is None and time.monotonic() < deadline,
                                "Auto-flush did not expose all events")
                        time.sleep(.01)
                        current, _, _ = snapshot(path)
                        require(len(before) <= len(current) <= expected,
                                "Visibility regressed or extra event")
                        before = current
                observation_us = (time.monotonic_ns() - start) // 1000
                require(child.poll() is None, "Child exited before intervention")
                if mode == "graceful":
                    child.stdin.write(b"close\n")
                    child.stdin.flush()
                    child.wait(timeout=15)
                    require(child.returncode == 0, "Graceful exit failed")
                    require("PASS Lab 29B3" in stdout.read_text().splitlines(),
                            "Missing graceful PASS")
                    if debug:
                        require(heaptrc_report_clean(read_heaptrc(heap)),
                                "Graceful HeapTrc failure")
                else:
                    child.kill()  # solo PID del proprio Popen, mai gruppi/nome
                    child.wait(timeout=15)
                    require(child.returncode == -signal.SIGKILL, "Not SIGKILL")
                    require("PASS Lab 29B3" not in stdout.read_text().splitlines(),
                            "Unexpected graceful completion")
                    # Nessuna finalizzazione HeapTrc e' possibile dopo SIGKILL.
                after, native_bytes, partial_bytes = snapshot(path)
                require(SEED <= len(before) <= len(after) <= expected,
                        "Lost visible data or invalid count")
                if mode in ("graceful", "manual", "forced", "auto-idle"):
                    require(len(after) == expected and partial_bytes == 0,
                            "Expected full recovery")
                if mode == "buffered-small":
                    require(len(before) == len(after) == SEED and partial_bytes == 0,
                            "Small buffered tail unexpectedly visible")
                if mode == "buffered-large":
                    require(SEED < len(after) <= expected, "No buffer spill observed")
                    require(before == after, "Unexpected post-kill change")
                if mode in ("manual", "forced"):
                    require(len(before) == expected, "Explicit flush not visible")
                # Auto-early: scheduling race, nessuna soglia di perdita.
                row = dict(mode=mode, ack=expected, checkpoint=SEED,
                    initial_ids=initial, before_ids=before, recovered_ids=after,
                    recovered=len(after), lost=expected-len(after),
                    tail_lost=expected-len(after), partial_bytes=partial_bytes,
                    native_bytes=native_bytes, observation_us=observation_us,
                    emit_us=emit_us, explicit_flush_us=explicit_flush_us,
                    returncode=child.returncode)
            finally:
                if child.poll() is None:
                    child.kill()
                    child.wait(timeout=10)
                if child.stdin and not child.stdin.closed:
                    child.stdin.close()
    (directory / "oracle.json").write_text(json.dumps(row, indent=2))
    return row


class Lab29B3Tests(unittest.TestCase):
    def run_case(self, mode):
        with tempfile.TemporaryDirectory(dir=ROOT / "build") as tmp:
            return scenario(DEBUG, Path(tmp), mode, True)

    def test_graceful_control(self):
        self.assertEqual(self.run_case("graceful")["lost"], 0)

    def test_small_buffer_crash(self):
        self.assertEqual(self.run_case("buffered-small")["lost"], 32)

    def test_large_buffer_crash(self):
        self.assertGreater(self.run_case("buffered-large")["recovered"], SEED)

    def test_explicit_flush_crash(self):
        for mode in ("manual", "forced"):
            with self.subTest(mode=mode):
                self.assertEqual(self.run_case(mode)["lost"], 0)

    def test_auto_flush_crash(self):
        self.run_case("auto-early")
        self.assertEqual(self.run_case("auto-idle")["lost"], 0)


if __name__ == "__main__":
    unittest.main()
