"""Oracle indipendente e supervisor Linux per Lab 23F.

Nessun DB reale, nessun kill per nome: solo PID child di questo runner.
Le funzioni sono riutilizzate dal runner benchmark release.
"""
import os
import re
import selectors
import shutil
import signal
import sqlite3
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEBUG = ROOT / "build/labs/23f-backup-recovery/23f-backup-recovery"
RELEASE = ROOT / "build/benchmarks/23f-backup-recovery/23f-backup-recovery"
MODES = ("one", "paged", "full", "synlz", "offline")


def require(condition, message):
    if not condition:
        raise AssertionError(message)


from external_support import heaptrc_environment, heaptrc_report_clean, read_heaptrc

def native(binary, directory, args, label, debug=False, expected=0):
    env = os.environ.copy()
    heap = directory / (label + ".heap")
    if debug:
        env = heaptrc_environment(heap)
    p = subprocess.run([str(binary), *map(str, args)], cwd=directory,
                       env=env, stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT, text=True, timeout=180)
    (directory / (label + ".log")).write_text(p.stdout)
    require(p.returncode == expected, f"{args}: rc={p.returncode}: {p.stdout}")
    if debug:
        report = read_heaptrc(heap)
        require(heaptrc_report_clean(report), f"HeapTrc: {report}")
    return p.stdout

def field(log, key):
    matches = re.findall(r"^" + re.escape(key) + r" (.+)$", log, re.M)
    require(len(matches) == 1, f"Missing/duplicate {key}: {log}")
    return matches[0].strip()


def oracle(path, n):
    # mode=ro evita la creazione accidentale di un DB vuoto. Nessuna
    # connessione nativa concorrente: tutti i child sono gia' terminati.
    require(path.is_file(), f"Missing DB: {path}")
    db = sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)
    try:
        require(db.execute("PRAGMA integrity_check").fetchall() == [("ok",)], "Integrity")
        require(db.execute("PRAGMA foreign_key_check").fetchall() == [], "Foreign keys")
        count = 0
        for count, row in enumerate(db.execute(
                "SELECT ID,Amount,Payload FROM Sample ORDER BY ID"), 1):
            require(row == (count, count % 20001 - 10000, f"{count:064d}"),
                    f"Unexpected row {row!r} at {count}")
        require(count == n, f"Expected {n} rows, got {count}")
    finally:
        db.close()


def standalone(path):
    for suffix in ("-wal", "-journal"):
        sidecar = Path(str(path) + suffix)
        require(not sidecar.exists() or sidecar.stat().st_size == 0,
                f"Non-standalone backup: {sidecar}")


def backup_case(binary, directory, mode, n, debug=False):
    log = native(binary, directory, (mode, n), "backup", debug)
    require("BACKUP_OK" in log.splitlines(), "No success marker")
    require(field(log, "JOURNAL_MODE") == "wal", "Not WAL")
    require(field(log, "SYNCHRONOUS") == "2", "Not FULL source")
    require(field(log, "AUTOCHECKPOINT") == "0", "Autocheckpoint")
    source = directory / "source.db"
    artifact = directory / "backup.db"
    standalone(artifact)
    oracle(source, n)
    oracle(artifact, n)
    restored = directory / "restored"
    restored.mkdir()
    start = time.perf_counter_ns()
    shutil.copyfile(artifact, restored / "source.db")
    copy_us = (time.perf_counter_ns() - start) / 1000
    recovery = native(binary, restored, ("recover",), "recover", debug)
    require(int(field(recovery, "COUNT")) == n, "Native restore count")
    oracle(restored / "source.db", n)
    compressed = directory / "backup.dbsynlz"
    return dict(mode=mode, rows=n, backup_us=int(field(log, "BACKUP_US")),
                restore_copy_us=copy_us, restore_open_us=int(field(recovery, "RECOVER_US")),
                decompress_us=int(field(log, "DECOMPRESS_US")) if mode == "synlz" else None,
                source_bytes=source.stat().st_size, backup_bytes=artifact.stat().st_size,
                compressed_bytes=compressed.stat().st_size if compressed.exists() else None,
                sqlite_version=field(log, "SQLITE_VERSION"),
                sqlite_source_id=field(log, "SQLITE_SOURCE_ID"))


def crash_case(binary, directory, uncommitted, n, debug=False):
    mode = "crash-uncommitted" if uncommitted else "crash-committed"
    marker = b"READY_UNCOMMITTED" if uncommitted else b"READY_COMMITTED"
    child = subprocess.Popen([str(binary), mode, str(n)], cwd=directory,
                             stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT)
    output = b""
    try:
        with selectors.DefaultSelector() as sel:
            sel.register(child.stdout, selectors.EVENT_READ)
            deadline = time.monotonic() + 120
            while marker not in output.splitlines():
                remaining = deadline - time.monotonic()
                require(remaining > 0 and sel.select(remaining), "Crash marker timeout")
                chunk = os.read(child.stdout.fileno(), 4096)
                require(bool(chunk), f"Child exited before marker: {output!r}")
                output += chunk
        child.kill()
        tail, _ = child.communicate(timeout=15)
        output += tail
        require(child.returncode == -signal.SIGKILL, f"Expected SIGKILL: {child.returncode}")
    finally:
        if child.poll() is None:
            child.kill()
            child.communicate(timeout=15)
        child.stdin.close()
        child.stdout.close()
        (directory / "crash.log").write_bytes(output)
    wal = directory / "source.db-wal"
    require(wal.is_file() and wal.stat().st_size > 32, "No WAL evidence")
    wal_bytes = wal.stat().st_size
    shm = directory / "source.db-shm"
    shm_bytes = shm.stat().st_size if shm.exists() else 0
    # Controllo negativo: clone del solo main file DOPO la morte del child.
    # Mai eliminare sidecar originali, mai usare cp live come backup.
    negative = directory / "negative"
    negative.mkdir()
    shutil.copyfile(directory / "source.db", negative / "source.db")
    oracle(negative / "source.db", 0)
    log = native(binary, directory, ("recover",), "recover", debug)
    require(int(field(log, "COUNT")) == n, "Native recovery count")
    oracle(directory / "source.db", n)
    report = output.decode(errors="replace")
    return dict(mode=mode, rows=n, recover_us=int(field(log, "RECOVER_US")),
                wal_bytes=wal_bytes, shm_bytes=shm_bytes,
                exit_code=child.returncode, sqlite_version=field(report, "SQLITE_VERSION"),
                sqlite_source_id=field(report, "SQLITE_SOURCE_ID"))


class Lab23fBackupTests(unittest.TestCase):
    def test_native_backup_restore_variants(self):
        for mode in MODES:
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as tmp:
                backup_case(DEBUG, Path(tmp), mode, 2048, True)

    def test_backup_abort_never_reports_success(self):
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            log = native(DEBUG, directory, ("abort", 2048), "abort", True)
            require("ABORTED" in log.splitlines(), "Missing abort")
            require("BACKUP_OK" not in log.splitlines(), "Abort falsely succeeded")
            oracle(directory / "source.db", 2048)

    def test_existing_destination_is_not_overwritten(self):
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            sentinel = directory / "backup.db"
            sentinel.write_bytes(b"preserve")
            native(DEBUG, directory, ("one", 1024), "reject", True, expected=1)
            self.assertEqual(sentinel.read_bytes(), b"preserve")

    def test_crash_after_ack(self):
        with tempfile.TemporaryDirectory() as tmp:
            crash_case(DEBUG, Path(tmp), False, 2048, True)

    def test_crash_uncommitted_rolls_back(self):
        with tempfile.TemporaryDirectory() as tmp:
            crash_case(DEBUG, Path(tmp), True, 2048, True)


if __name__ == "__main__":
    unittest.main()
