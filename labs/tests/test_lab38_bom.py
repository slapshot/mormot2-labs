"""Oracle SQLite indipendente per Unit of Work e stato residente."""
import os
import sqlite3
import tempfile
import unittest
from pathlib import Path
from test_lab23f_backup import ROOT, native, field, require

LAB = "38-resident-bom"
DEBUG = os.environ.get("LAB38_RELEASE") != "1"
BINARY = ROOT / ("build/labs" if DEBUG else "build/benchmarks") / LAB / LAB


def scenario(mode, expected_rows, expected_events):
    with tempfile.TemporaryDirectory() as tmp:
        directory = Path(tmp)
        log = native(BINARY, directory, (mode,), mode, DEBUG)
        require(f"PASS Lab 38 {mode}" in log.splitlines(), "Missing PASS")
        path = directory / "bom.db"
        require(path.is_file(), "Missing database")
        db = sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)
        try:
            require(db.execute("PRAGMA integrity_check").fetchall() == [("ok",)], "Integrity")
            rows = db.execute("SELECT ID,Revision,Health FROM Lab38Monitor ORDER BY ID").fetchall()
            events = db.execute("SELECT MonitorKey,Revision,Health FROM Lab38Transition "
                                "ORDER BY MonitorKey,Revision").fetchall()
            require(rows == expected_rows, f"Unexpected state: {rows}")
            require(events == expected_events, f"Unexpected journal: {events}")
        finally:
            db.close()
        if mode == "workload":
            elapsed = int(field(log, "COMMIT_US"))
            require(elapsed >= 0, "Timer")
            print(f"LAB38 workload 30 transactions, 60 transitions: {elapsed} us", flush=True)


class Lab38Tests(unittest.TestCase):
    def test_commit_identity_dirty_eviction_and_snapshot(self):
        scenario("commit", [(1,1,1),(2,1,2),(3,0,0)], [(1,1,1),(2,1,2)])

    def test_known_rollback_restores_ram_and_database(self):
        scenario("rollback", [(1,0,0),(2,0,0),(3,0,0)], [])

    def test_stale_version_rolls_back_entire_unit_of_work(self):
        scenario("conflict", [(1,1,1),(2,0,0),(3,0,0)], [(1,1,1)])

    def test_lost_acknowledgement_invalidates_resident_scope(self):
        scenario("uncertain", [(1,1,1),(2,1,2),(3,0,0)], [(1,1,1),(2,1,2)])

    def test_repeated_transactions(self):
        scenario("workload", [(1,30,2),(2,30,2),(3,0,0)],
                 [(key, rev, 1 if rev % 2 else 2) for key in (1,2) for rev in range(1,31)])
