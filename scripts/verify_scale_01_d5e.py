#!/usr/bin/env python3
"""Offline independent verifier for SCALE-01D5E server and remote-client evidence."""
import argparse
import hashlib
import json
import re
import sqlite3
import tarfile
import shutil
from pathlib import Path


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha256(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def safe_extract(archive, destination):
    destination.mkdir(parents=True, exist_ok=True)
    root = destination.resolve()
    with tarfile.open(archive, "r:xz") as tar:
        for member in tar.getmembers():
            target = (destination / member.name).resolve()
            require(target == root or root in target.parents, "Unsafe client archive path")
            require(member.isfile() or member.isdir(), "Unsupported client archive member")
        tar.extractall(destination)


def server_final_metrics(log_path):
    text = log_path.read_text(errors="replace")
    require("DEFERRED_FINAL\n" in text, "Missing DEFERRED_FINAL in server log")
    require("ANALYTICS_FINAL\n" in text, "Missing ANALYTICS_FINAL in server log")
    values = {}
    for key, value in re.findall(r"^((?:click|deferred)_\w+) (\d+)$", text, re.MULTILINE):
        values[key] = int(value)
    required = (
        "deferred_accepted", "deferred_pending", "deferred_errors",
        "deferred_attempt_302", "deferred_attempt_503", "deferred_rejected",
        "click_accepted", "click_committed", "click_pending", "click_queued",
        "click_waiting", "click_wait_confirmed", "click_wait_failed",
        "click_wait_timeout", "click_unconfirmed", "click_failed",
        "click_durable_seq", "click_rejected", "click_batches",
    )
    missing = [key for key in required if key not in values]
    require(not missing, "Missing final server metrics: " + ",".join(missing))
    accounting = (
        values["deferred_pending"] == 0 and values["deferred_errors"] == 0 and
        values["click_pending"] == 0 and values["click_queued"] == 0 and
        values["click_waiting"] == 0 and values["click_unconfirmed"] == 0 and
        values["click_failed"] == 0 and
        values["deferred_accepted"] == values["click_accepted"] ==
        values["click_committed"] ==
        values["deferred_attempt_302"] + values["deferred_attempt_503"] and
        values["deferred_attempt_302"] == values["click_wait_confirmed"] and
        values["deferred_attempt_503"] ==
        values["click_wait_failed"] + values["click_wait_timeout"] and
        values["click_durable_seq"] == values["click_accepted"]
    )
    return values, accounting


def read_observed(client_root):
    phase_dirs = sorted((client_root).glob("ramp-*")) + sorted(client_root.glob("repeat-*")) + sorted(client_root.glob("soak-*"))
    files = [directory / "observed.tsv" for directory in phase_dirs
             if (directory / "observed.tsv").is_file()]
    records = []
    for path in files:
        with path.open() as source:
            for line_number, line in enumerate(source, 1):
                fields = line.split()
                require(len(fields) == 2, f"Malformed observed record: {path}:{line_number}")
                seq, rank = map(int, fields)
                require(seq > 0 and rank > 0, f"Invalid observed identity: {path}:{line_number}")
                records.append((seq, f"l{rank}"))
    return files, records


def verify_databases(server_root, observed):
    click_db = server_root / "clicks.db"
    catalog_db = server_root / "links.db"
    require(click_db.is_file() and catalog_db.is_file(), "Server SQLite DB files missing")

    with sqlite3.connect(f"file:{click_db}?mode=ro", uri=True) as conn:
        click_integrity = conn.execute("PRAGMA integrity_check").fetchall()
        require(click_integrity == [("ok",)], "Click database integrity_check failed")
        require(conn.execute("SELECT run_id FROM runs").fetchall() == [(1,)],
                "Unexpected click run namespace")
        rows, low, high, wrong = conn.execute(
            "SELECT count(*),coalesce(min(seq),0),coalesce(max(seq),0),"
            "coalesce(sum(CASE WHEN run_id<>1 OR occurred<=0 OR "
            "code<>'l'||CAST(substr(code,2) AS INTEGER) OR "
            "CAST(substr(code,2) AS INTEGER) NOT BETWEEN 1 AND 1000000 "
            "THEN 1 ELSE 0 END),0) FROM clicks"
        ).fetchone()
        require(wrong == 0 and (rows == 0 or (low == 1 and high == rows)),
                "Click sequence/domain validation failed")
        journal_rows = conn.execute("SELECT count(*) FROM click_journal").fetchone()[0]
        require(journal_rows == 0, "Click journal was not drained")
        conn.execute("CREATE TEMP TABLE observed(seq INTEGER PRIMARY KEY, code TEXT NOT NULL)")
        conn.executemany("INSERT INTO observed VALUES (?,?)", observed)
        observed_count = conn.execute("SELECT count(*) FROM observed").fetchone()[0]
        require(observed_count == len(observed), "Duplicate observed click sequence")
        mismatches = conn.execute(
            "SELECT count(*) FROM observed o LEFT JOIN main.clicks c "
            "ON c.run_id=1 AND c.seq=o.seq WHERE c.seq IS NULL OR c.code<>o.code"
        ).fetchone()[0]
        require(mismatches == 0, "Observed HTTP identity/payload does not match SQLite")
        observed_missing = conn.execute(
            "SELECT count(*) FROM clicks c LEFT JOIN observed o "
            "ON o.seq=c.seq WHERE o.seq IS NULL"
        ).fetchone()[0]

    with sqlite3.connect(f"file:{catalog_db}?mode=ro", uri=True) as conn:
        catalog_integrity = conn.execute("PRAGMA integrity_check").fetchall()
        require(catalog_integrity == [("ok",)], "Catalog database integrity_check failed")
        catalog_rows, invalid = conn.execute(
            "SELECT count(*),coalesce(sum(CASE WHEN "
            "code<>'l'||CAST(substr(code,2) AS INTEGER) OR "
            "CAST(substr(code,2) AS INTEGER) NOT BETWEEN 1 AND 1000000 OR "
            "target<>'https://example.invalid/v1/'||substr(code,2) OR "
            "expires<>0 OR active<>1 THEN 1 ELSE 0 END),0) FROM links"
        ).fetchone()
        require(catalog_rows == 1_000_000 and invalid == 0,
                "Catalog row count or canonical state mismatch")

    return {
        "click_integrity": click_integrity[0][0],
        "catalog_integrity": catalog_integrity[0][0],
        "click_rows": rows,
        "click_min_seq": low,
        "click_max_seq": high,
        "journal_rows": journal_rows,
        "observed_ids": observed_count,
        "observed_payload_mismatches": mismatches,
        "persisted_clicks_not_observed": observed_missing,
        "catalog_rows": catalog_rows,
        "catalog_invalid_rows": invalid,
        "click_db_bytes": click_db.stat().st_size,
        "catalog_db_bytes": catalog_db.stat().st_size,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--server-dir", required=True, type=Path)
    parser.add_argument("--client-archive", required=True, type=Path)
    args = parser.parse_args()
    server_root = args.server_dir.expanduser().resolve()
    client_archive = args.client_archive.expanduser().resolve()
    require(server_root.is_dir(), "Server evidence directory missing")
    require(client_archive.is_file(), "Client archive missing")

    sidecar = Path(str(client_archive) + ".sha256")
    archive_digest = sha256(client_archive)
    if sidecar.is_file():
        expected = sidecar.read_text().split()[0]
        require(expected == archive_digest, "Client archive SHA256 mismatch")

    imported = server_root / "client-import"
    safe_extract(client_archive, imported)
    shutil.copy2(client_archive, imported / client_archive.name)
    if sidecar.is_file():
        shutil.copy2(sidecar, imported / sidecar.name)
    roots = [p for p in imported.iterdir() if p.is_dir() and (p / "result.json").is_file()]
    require(len(roots) == 1, "Expected exactly one client archive root containing result.json")
    client_root = roots[0]
    client_result = json.loads((client_root / "result.json").read_text())
    require(client_result.get("campaign") == "SCALE-01D5E", "Unexpected client campaign")

    observed_files, observed = read_observed(client_root)
    final, server_accounting = server_final_metrics(server_root / "server.log")
    database = verify_databases(server_root, observed)
    observed_matches_server = len(observed) == final["deferred_attempt_302"]
    database["observed_matches_server_302"] = observed_matches_server
    database["server_302_not_observed"] = final["deferred_attempt_302"] - len(observed)

    client_selected = client_result.get("selected_rate")
    client_capacity_pass = client_selected is not None and client_result.get("status") in (
        "REMOTE FULL RATE GATE PASS",
        "REMOTE SHORT RATE GATE PASS / FULL DURATION NOT RUN",
    )
    database_integrity_pass = (
        database["click_integrity"] == "ok" and
        database["catalog_integrity"] == "ok" and
        database["catalog_rows"] == 1_000_000 and
        database["catalog_invalid_rows"] == 0 and
        database["click_rows"] == final["click_accepted"] and
        database["observed_payload_mismatches"] == 0 and
        database["journal_rows"] == 0
    )
    workload_observed = final["click_accepted"] > 0 and database["observed_ids"] > 0
    persistence_and_accounting_pass = (
        server_accounting and database_integrity_pass and workload_observed and
        observed_matches_server
    )
    final_report = {
        "campaign": "SCALE-01D5E",
        "client_archive": client_archive.name,
        "client_archive_sha256": archive_digest,
        "client_status": client_result.get("status"),
        "client_failure_stage": client_result.get("failure_stage"),
        "client_error": client_result.get("error"),
        "client_selected_rate": client_selected,
        "client_phases": client_result.get("phases", []),
        "server_accounting_pass": server_accounting,
        "workload_observed": workload_observed,
        "observed_matches_server_302": observed_matches_server,
        "database_integrity_pass": database_integrity_pass,
        "database": database,
        "server_final_metrics": final,
        "persistence_and_accounting_pass": persistence_and_accounting_pass,
        "capacity_gate_pass": client_capacity_pass,
        "scope": "separate LAN client/server; includes LAN latency; not isolated disk or WAN qualification",
    }
    final_report["overall_status"] = (
        "REMOTE FULL RATE QUALIFIED"
        if persistence_and_accounting_pass and client_result.get("status") == "REMOTE FULL RATE GATE PASS" else
        "REMOTE SHORT SCREEN PASS / FULL QUALIFICATION OPEN"
        if persistence_and_accounting_pass and client_result.get("status") == "REMOTE SHORT RATE GATE PASS / FULL DURATION NOT RUN" else
        "PERSISTENCE VERIFIED / CAPACITY NOT QUALIFIED"
        if persistence_and_accounting_pass else
        "DATABASE INTEGRITY ONLY / NO WORKLOAD"
        if database_integrity_pass and not workload_observed else
        "EVIDENCE REVIEW REQUIRED"
    )
    report_path = server_root / "verification.json"
    report_path.write_text(json.dumps(final_report, indent=2) + "\n")
    print(json.dumps(final_report, indent=2))

    archive = server_root.with_name(server_root.name + "-complete.tar.xz")
    with tarfile.open(archive, "w:xz", preset=6) as tar:
        tar.add(server_root, arcname=server_root.name)
    digest = sha256(archive)
    Path(str(archive) + ".sha256").write_text(f"{digest}  {archive.name}\n")
    print(f"FINAL_ARCHIVE={archive}")
    print(f"FINAL_SHA256={digest}")
    return 0 if final_report["persistence_and_accounting_pass"] else 2


if __name__ == "__main__":
    raise SystemExit(main())
