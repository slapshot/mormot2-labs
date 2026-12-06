"""Lab12: run real FPC/mORMot2 process and independently inspect SQLite file.

The stdlib sqlite3 reader ensures that another process can read the
committed WAL data. It does NOT simulate power failure or concurrent writers.
"""

from __future__ import annotations

import re
import sqlite3
import subprocess
import tempfile
import unittest
from pathlib import Path

from external_support import (
    ROOT,
    binary_path,
    heaptrc_environment,
    heaptrc_report_clean,
    read_heaptrc,
)
from source_support import uses_of


LAB = "12-sqlite-persistence"
BIN = binary_path(LAB)


class Lab12PersistenceContracts(unittest.TestCase):
    def run_ok(self, *args: str) -> str:
        self.assertTrue(BIN.is_file(), f"Compile before testing: {BIN}")
        with tempfile.TemporaryDirectory(prefix="mormot-lab12-heap-") as folder:
            log = Path(folder) / "heaptrc.log"
            proc = subprocess.run(
                [str(BIN), *args],
                cwd=ROOT,
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
                timeout=30,
                check=False,
                env=heaptrc_environment(log),
            )
            output = proc.stdout + "\n" + proc.stderr
            report = read_heaptrc(log)
            self.assertEqual(proc.returncode, 0, output + "\n" + report)
            self.assertTrue(
                heaptrc_report_clean(report),
                f"Lab12 leaked or HeapTrc report absent:\n{report}\n{output}",
            )
            return output

    @staticmethod
    def table_count(db: Path, table: str) -> int:
        with sqlite3.connect(db) as conn:
            return conn.execute(f'SELECT count(*) FROM "{table}"').fetchone()[0]

    def test_file_wal_full_durable_reopen_and_independent_reader(self) -> None:
        with tempfile.TemporaryDirectory(prefix="mormot-lab12-db-") as folder:
            db = Path(folder) / "fixture.sqlite3"
            self.assertFalse(db.exists())
            output = self.run_ok("write", str(db))
            receipt = re.search(
                r"(?m)^WRITTEN,observation_id=(\d+),work_id=(\d+)$", output,
            )
            self.assertIsNotNone(receipt, output)
            observation_id, work_id = map(int, receipt.groups())
            self.assertGreater(observation_id, 0)
            self.assertGreater(work_id, 0)

            # Verify in a new Pascal process, not the original server.
            self.assertIn(
                f"REOPEN_OK,observation_id={observation_id},work_id={work_id}",
                self.run_ok("verify", str(db), str(observation_id), str(work_id)),
            )
            self.assertIn(
                "CONFIG_OK,WAL=1,SYNCHRONOUS=FULL,LOCKING=NORMAL",
                self.run_ok("config", str(db)),
            )

            # Independent Python stdlib SQLite engine, not mORMot.
            with sqlite3.connect(db) as conn:
                self.assertEqual(conn.execute("PRAGMA journal_mode").fetchone()[0], "wal")
                observation = conn.execute(
                    'SELECT ProducerKey,EventKey,AssetKey,CollectedAtMs,ReceivedAtMs,HealthCode '
                    'FROM Lab12Observation WHERE ID=?', (observation_id,),
                ).fetchone()
                self.assertEqual(observation, ("producer-1", "event-1", "asset-1",
                                               99000, 100000, 1))
                # TOrmCaseSensitive maps RawUtf8 as standard SQLite BINARY.
                # These comparisons must work without mORMot's extension.
                self.assertEqual(
                    conn.execute(
                        'SELECT ID FROM Lab12Observation WHERE ProducerKey=?',
                        ("producer-1",),
                    ).fetchall(),
                    [(observation_id,)],
                )
                self.assertEqual(
                    conn.execute(
                        'SELECT ID FROM Lab12Observation WHERE ProducerKey=?',
                        ("PRODUCER-1",),
                    ).fetchall(),
                    [],
                    "Producer identities must be case-sensitive",
                )
                schemas = conn.execute(
                    "SELECT sql FROM sqlite_master WHERE type='table' "
                    "AND name IN ('Lab12Observation','Lab12EvalWork')"
                ).fetchall()
                self.assertEqual(len(schemas), 2)
                self.assertFalse(
                    any("SYSTEMNOCASE" in row[0].upper() for row in schemas),
                    "ORM schema must not require a private mORMot collation",
                )
                work = conn.execute(
                    'SELECT ObservationId,MonitorKey,DueAtMs '
                    'FROM Lab12EvalWork WHERE ID=?', (work_id,),
                ).fetchone()
                self.assertEqual(work, (observation_id, "monitor-1", 160000))
            self.assertTrue(db.is_file())

    def test_failure_after_first_insert_rolls_back_both_tables(self) -> None:
        with tempfile.TemporaryDirectory(prefix="mormot-lab12-rollback-") as folder:
            db = Path(folder) / "rollback.sqlite3"
            out = self.run_ok("rollback", str(db))
            self.assertIn("ROLLBACK_INJECTED_OK", out)
            self.assertEqual(self.table_count(db, "Lab12Observation"), 0)
            self.assertEqual(self.table_count(db, "Lab12EvalWork"), 0)

    def test_composite_unique_index_rejects_duplicate_without_fanout(self) -> None:
        with tempfile.TemporaryDirectory(prefix="mormot-lab12-unique-") as folder:
            db = Path(folder) / "unique.sqlite3"
            self.assertIn("WRITTEN,", self.run_ok("write", str(db)))
            out = self.run_ok("duplicate", str(db))
            self.assertIn("DUPLICATE_REJECTED", out)
            self.assertEqual(self.table_count(db, "Lab12Observation"), 1)
            self.assertEqual(self.table_count(db, "Lab12EvalWork"), 1)
            with sqlite3.connect(db) as conn:
                names = {row[1] for row in
                         conn.execute('PRAGMA index_list("Lab12Observation")')}
                self.assertIn("UX_Lab12Observation_ProducerEvent", names)
                index_info = conn.execute(
                    'PRAGMA index_xinfo("UX_Lab12Observation_ProducerEvent")'
                ).fetchall()
                key_collations = [row[4] for row in index_info if row[5]]
                self.assertEqual(
                    key_collations, ["BINARY", "BINARY"],
                    "The dedup index must use standard case-sensitive collation",
                )

    def test_contracts_never_depend_on_database_and_invalid_cli(self) -> None:
        root = ROOT / "labs" / LAB
        expected = {
            "lab.persist.contracts": set(),
            "lab.persist.application": {"lab.persist.contracts"},
            "lab.persist.sqlite": {"lab.persist.contracts"},
        }
        for unit, deps in expected.items():
            with self.subTest(unit=unit):
                imports = uses_of(root / (unit + ".pas"))
                self.assertEqual(
                    {i for i in imports if i.startswith("lab.")}, deps,
                )
                if unit != "lab.persist.sqlite":
                    self.assertFalse(
                        any(i.startswith(("mormot.", "sqlite")) for i in imports),
                        f"Domain/application cannot import ORM or database: {imports}",
                    )
        app_source = (root / "lab.persist.application.pas").read_text()
        self.assertIn("FWriter.Append(Value, Receipt)", app_source)
        # Regression: in mORMot2@6dbdf7453 the UTF-8 conversion
        # functions are declared by mormot.core.unicode, not base.
        adapter_imports = uses_of(root / "lab.persist.sqlite.pas")
        self.assertIn("mormot.core.unicode", adapter_imports)
        # mORMot2's default TOrm+RawUtf8 uses SYSTEMNOCASE, unavailable
        # in third-party SQLite readers. Identity columns need BINARY.
        adapter_source = (root / "lab.persist.sqlite.pas").read_text()
        self.assertIn(
            "TOrmLab12Observation = class(TOrmCaseSensitive)", adapter_source
        )
        self.assertIn(
            "TOrmLab12EvalWork = class(TOrmCaseSensitive)", adapter_source
        )

        self.assertTrue(BIN.is_file(), f"Compile before testing: {BIN}")
        for args in (("test",), ("write",), ("verify", "bad.db", "1", "0")):
            with self.subTest(args=args):
                proc = subprocess.run(
                    [str(BIN), *args],
                    cwd=ROOT,
                    stdin=subprocess.DEVNULL,
                    capture_output=True,
                    text=True,
                    timeout=5,
                    check=False,
                )
                self.assertEqual(proc.returncode, 2, proc.stdout + proc.stderr)
                self.assertIn("Usage: 12-sqlite-persistence",
                              proc.stdout + proc.stderr)


if __name__ == "__main__":
    unittest.main()
