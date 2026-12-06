"""Gate indipendente SQLite: parita' completa, rollback, duplicati e ownership."""
import sqlite3
from contextlib import closing
import subprocess
import tempfile
import unittest
from pathlib import Path
from external_support import binary_path, heaptrc_environment, heaptrc_report_clean, read_heaptrc

BIN = binary_path("23-sqlite-orm")
MODES = ("orm-auto", "orm", "batch", "raw-prepare", "raw-reuse", "raw-multi")


def expected_rows(count):
    labels = ("camera", "caffè", "l'ospite", "")
    return [(i+1, i % 128, i % 20001 - 10000, labels[i % 4]) for i in range(count)]


def verify_db(path, count):
    # Lettura dopo chiusura del writer. Non aprire accidentalmente un file inesistente.
    with closing(sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)) as db:
        if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
            raise AssertionError("SQLite integrity_check failed")
        if db.execute("PRAGMA journal_mode").fetchone() != ("wal",):
            raise AssertionError("journal_mode differs")
        if not any(row[1] == "UX_Lab23_SeqNo" and row[2] == 1
                   for row in db.execute("PRAGMA index_list('Lab23Row')")):
            raise AssertionError("Missing UNIQUE index")
        if [row[2] for row in db.execute("PRAGMA index_info('UX_Lab23_SeqNo')")] != ["SeqNo"]:
            raise AssertionError("Wrong UNIQUE index columns")
        actual = db.execute("SELECT ID,SeqNo,Sensor,Amount,LabelText FROM Lab23Row ORDER BY SeqNo")
        for i, expected in enumerate(expected_rows(count), 1):
            row = actual.fetchone()
            if row != (i, *expected):
                raise AssertionError(f"Fixture mismatch at row {i}: {row!r}")
        if actual.fetchone() is not None:
            raise AssertionError("Extra database row")


class Lab23Tests(unittest.TestCase):
    def checked(self, tmp, mode, count, chunk, sync="full", fault=None, code=0):
        path = Path(tmp) / "lab23.sqlite"
        heap = Path(tmp) / "heaptrc.log"
        args = [str(BIN), mode, str(path), str(count), str(chunk), sync]
        if fault:
            args.append(fault)
        p = subprocess.run(args, capture_output=True, text=True, encoding="utf-8",
                           timeout=30, env=heaptrc_environment(heap))
        report = read_heaptrc(heap)
        self.assertEqual(p.returncode, code, p.stdout + p.stderr + report)
        self.assertTrue(heaptrc_report_clean(report), p.stdout + p.stderr + report)
        return path, p

    def test_modes_equivalent(self):
        for mode in MODES:
            for chunk in ((1,) if mode == "orm-auto" else (1, 37, 131)):
                with self.subTest(mode=mode, chunk=chunk), tempfile.TemporaryDirectory() as tmp:
                    path, p = self.checked(tmp, mode, 131, chunk)
                    self.assertIn("SYNCHRONOUS 2", p.stdout)
                    self.assertIn("RESULT mode=" + mode, p.stdout)
                    verify_db(path, 131)

    def test_rollback(self):
        for mode in MODES[1:]:
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as tmp:
                path, p = self.checked(tmp, mode, 37, 37, fault="rollback", code=1)
                self.assertIn("Injected rollback before commit", p.stderr)
                verify_db(path, 0)

    def test_duplicate_rollback(self):
        for mode in MODES[1:]:
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as tmp:
                path, p = self.checked(tmp, mode, 37, 37, fault="duplicate", code=1)
                self.assertNotIn("FAULT NOT REJECTED", p.stderr)
                verify_db(path, 0)

    def test_durability_settings(self):
        for sync, value in (("full", 2), ("normal", 1), ("off", 0)):
            with self.subTest(sync=sync), tempfile.TemporaryDirectory() as tmp:
                path, p = self.checked(tmp, "batch", 37, 37, sync)
                self.assertIn("SYNCHRONOUS " + str(value), p.stdout)
                self.assertIn("JOURNAL_MODE wal", p.stdout)
                self.assertIn("LOCKING_MODE normal", p.stdout)
                verify_db(path, 37)

    def test_refuse_existing_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "lab23.sqlite"
            path.write_bytes(b"untouched")
            self.checked(tmp, "orm", 37, 37, code=1)
            self.assertEqual(path.read_bytes(), b"untouched")

    def test_invalid_cli(self):
        with tempfile.TemporaryDirectory() as tmp:
            path, _ = self.checked(tmp, "orm-auto", 37, 37, code=2)
            self.assertFalse(path.exists())
