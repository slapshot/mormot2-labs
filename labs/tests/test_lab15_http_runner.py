"""Orchestration and accounting tests for the shared Lab 15/16 HTTP runner."""

from array import array
from collections import Counter
import importlib.util
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from external_support import ROOT


SCRIPT = ROOT / "scripts" / "benchmark-http.py"
SPEC = importlib.util.spec_from_file_location("benchmark_http", SCRIPT)
runner = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = runner
SPEC.loader.exec_module(runner)


class HttpBenchmarkRunnerTests(unittest.TestCase):
    def test_cli_rejects_unbounded_or_unknown_profiles(self):
        for arguments in (("--profile", "forever"), ("--lab", "13"), ("--connections", "33")):
            with self.subTest(arguments=arguments):
                result = subprocess.run([sys.executable, str(SCRIPT), *arguments],
                                        capture_output=True, timeout=5)
                self.assertEqual(result.returncode, 2)

    def test_cases_and_binaries_are_isolated(self):
        cases = list(runner.screens("both", (1, 2, 4, 8)))
        self.assertEqual(len(set(cases)), 26)
        self.assertEqual(len({runner.release_binary(mm) for mm in runner.ALLOCATORS}), 2)
        self.assertTrue(all(case.transport == "async" and case.workers == 4
                            for case in cases if case.lab == "16"))
        self.assertEqual({case.workers for case in runner.screens("16", (1, 2))}, {2})
        self.assertGreaterEqual(runner.ephemeral_port(), 1024)

    def test_ephemeral_port_avoids_previously_used_ports(self):
        with patch.object(runner.socket, "socket") as socket_class:
            reservation = socket_class.return_value.__enter__.return_value
            reservation.getsockname.side_effect = [("127.0.0.1", 50000), ("127.0.0.1", 50001)]
            self.assertEqual(runner.ephemeral_port({50000}), 50001)
            self.assertEqual(reservation.bind.call_count, 2)

    def test_link_map_distinguishes_allocator_objects(self):
        rtl = " 0x0000000000405000 SYSTEM_$$_SYSGETMEM$QWORD$$POINTER\n"
        native = (" 0x0000000000425000 MORMOT.CORE.FPCX64MM_$$__GETMEM$QWORD$$POINTER\n"
                  " 0x0000000000426000 MORMOT.CORE.FPCX64MM_$$_init$\n")
        with tempfile.TemporaryDirectory() as folder:
            link_map = Path(folder) / "link.map"
            link_map.write_text(rtl)
            self.assertFalse(runner.read_link_map(link_map, "rtl")["fpcx64mm_getmem"])
            with self.assertRaises(ValueError):
                runner.read_link_map(link_map, "fpcx64mm")
            link_map.write_text(rtl + native)
            self.assertTrue(runner.read_link_map(link_map, "fpcx64mm")["fpcx64mm_getmem"])
            with self.assertRaises(ValueError):
                runner.read_link_map(link_map, "rtl")

    def test_counters_and_quantiles_only_include_successful_responses(self):
        first = dict(ticks=0, rss_kib=100, hwm_kib=100, threads=2, affinity="0-3")
        last = dict(first, ticks=100, rss_kib=90, hwm_kib=150, threads=4)
        counts = Counter(dict(attempts=106, **dict.fromkeys(runner.ERRORS, 1)))
        observed = array("Q", (number * 1_000_000 for number in range(100, 0, -1)))
        results = [(counts, observed, 2.0, 3.0)]
        result = runner.summarize_load(results, first, [first, last], 2.0)
        self.assertEqual((result["success"], result["errors"], result["successful_rps"]), (100, 6, 50))
        self.assertEqual((result["p50_ms"], result["p95_ms"], result["p99_ms"]), (50, 95, 99))
        self.assertEqual((result["rss_peak_sampled_kib"], result["hwm_kib"],
                          result["threads_peak_sampled"]), (100, 150, 4))
        counts["attempts"] += 1
        with self.assertRaisesRegex(ValueError, "accounting"):
            runner.summarize_load(results, first, [first, last], 2.0)

    def test_socket_and_protocol_failures_are_counted(self):
        for fault, method, counter in (
            (OSError("connect"), "connect", "connect_error"),
            (OSError("write"), "request", "write_error"),
            (runner.http.client.BadStatusLine("bad"), "getresponse", "read_error"),
            (TimeoutError(), "getresponse", "timeout"),
        ):
            with self.subTest(counter=counter), patch.object(runner, "connection") as make:
                conn = make.return_value
                conn.sock = None
                getattr(conn, method).side_effect = fault
                with patch.object(runner.time, "monotonic", side_effect=[0, 0, 2, 2]):
                    counts, successes, _, _ = runner.load_connection(12345, b"body", 0, 1)
                self.assertEqual(counts["attempts"], 1)
                self.assertEqual(counts[counter], 1)
                self.assertFalse(successes)
                conn.close.assert_called()

    def test_status_and_body_are_separate_failures(self):
        for status, body, counter in ((204, b"", "wrong_status"), (200, b"wrong", "wrong_body")):
            with self.subTest(counter=counter), patch.object(runner, "connection") as make:
                conn = make.return_value
                conn.sock = object()
                response = conn.getresponse.return_value.__enter__.return_value
                response.status = status
                response.read.return_value = body
                with patch.object(runner.time, "monotonic", side_effect=[0, 0, 2, 2]):
                    counts, successes, _, _ = runner.load_connection(12345, b"correct", 0, 1)
                self.assertEqual(counts["attempts"], 1)
                self.assertEqual(counts[counter], 1)
                self.assertFalse(successes)

    def test_owned_server_is_reaped_on_client_failure(self):
        with tempfile.TemporaryDirectory() as folder:
            directory = Path(folder)
            binary = directory / "fixture"
            binary.write_text(f"#!{sys.executable}\n"
                              "import sys\n"
                              "port, transport, workers, option = sys.argv[1:]\n"
                              "print(f'READY lab13 127.0.0.1:{port} transport={transport} "
                              "workers={workers} options={option}', flush=True)\n"
                              "sys.stdin.readline()\n")
            binary.chmod(0o700)
            row = {}
            case = runner.Case("15", "rtl", "async", 2)
            with self.assertRaisesRegex(ValueError, "consumer"):
                with runner.serve(binary, case, directory, row) as (proc, _):
                    raise ValueError("consumer")
            self.assertEqual(row["server_exit_code"], 0)
            with self.assertRaises(ProcessLookupError):
                os.kill(proc.pid, 0)

    def test_nonzero_startup_is_recorded_and_reaped(self):
        with tempfile.TemporaryDirectory() as folder:
            directory = Path(folder)
            binary = directory / "fixture"
            binary.write_text("#!/bin/sh\nexit 3\n")
            binary.chmod(0o700)
            row = {}
            with self.assertRaisesRegex(RuntimeError, r"exited.*3"):
                with runner.serve(binary, runner.Case("15", "rtl", "sync", 2), directory, row):
                    self.fail("failed child cannot be ready")
            self.assertEqual(row["server_exit_code"], 3)

    def test_confirmation_pairs_compare_with_their_own_baselines(self):
        from dataclasses import asdict

        cases = list(runner.screens("both", (1, 2, 4, 8)))
        rows = [dict(asdict(case), stage="screen", status="PASS",
                     successful_rps=1000 if case.transport == "sync" and case.workers == 2
                     else case.workers + 100 * (case.option == "smooth"))
                for case in cases]
        pairs = list(runner.confirmation_cases(cases, rows))
        self.assertEqual(len(pairs), 4)
        for baseline, candidate in pairs:
            self.assertEqual((baseline.lab, baseline.allocator),
                             (candidate.lab, candidate.allocator))
            self.assertEqual(baseline.option, "baseline")
            if baseline.lab == "15":
                self.assertEqual((baseline.transport, baseline.workers), ("sync", 2))
                self.assertEqual(candidate.workers, 8)
            else:
                self.assertEqual((candidate.transport, candidate.workers, candidate.option),
                                 ("async", 4, "smooth"))


if __name__ == "__main__":
    unittest.main()
