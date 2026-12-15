#!/usr/bin/env python3
"""Regression tests for the unified benchmark report parser."""
import importlib.util
import re
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location(
    "unified_summary", Path(__file__).with_name("summarize-restmemory-c4-03-unified.py"))
summary = importlib.util.module_from_spec(spec)
spec.loader.exec_module(summary)


class MatchGroupsTest(unittest.TestCase):
    def test_single_group_is_not_truncated(self):
        pattern = re.compile(r"^BENCH_MEMORY after_idle VmHWM:\s+(\d+)\s+kB$", re.M)
        groups = summary.one(pattern, "BENCH_MEMORY after_idle VmHWM:\t40532 kB\n", "RSS")
        self.assertEqual(groups, ("40532",))
        self.assertEqual(int(groups[0]), 40532)

    def test_multiple_groups(self):
        self.assertEqual(summary.one(re.compile(r"(\d+):(\d+)"), "100:200", "time"),
                         ("100", "200"))

    def test_missing_and_duplicate(self):
        pattern = re.compile(r"(\d+)")
        for text in ("missing", "1 2"):
            with self.assertRaises(SystemExit):
                summary.one(pattern, text, "sample")


if __name__ == "__main__":
    unittest.main()
