"""Oracle indipendente: cardinalità, risultati, lifetime e UTF-8."""
import json
import tempfile
import unittest
from pathlib import Path
from lab_support import ROOT, native, field, require

LAB = "30-data-collections"
DEBUG = ROOT / "build/labs" / LAB / LAB
RELEASE = ROOT / "build/benchmarks" / LAB / LAB
LISTS = ("dyn-list", "generic-list", "rtl-list")
HASHES = ("hashed", "hashed-grow", "dictionary", "rtl-dictionary")
RESIDENT = ("records", "objects", "identity")
MODES = LISTS + HASHES + RESIDENT + ("unicode",)
HEX = ("41", "c3a9", "ceb1", "e4b8ad", "f09f9880", "65cc81",
       "410042", "c080", "eda080", "f09f98", "f4908080", "80")


def scenario(binary, directory, mode, n, debug=False):
    out = native(binary, directory, (mode, n), "run", debug)
    require("PASS Lab 30" in out.splitlines(), "Missing PASS")
    row = dict(mode=mode, count=int(field(out, "COUNT")),
               checksum=int(field(out, "CHECKSUM")),
               read_us=int(field(out, "READ_US")))
    require(row["count"] == n and row["read_us"] >= 0, "Count/time")
    if mode == "unicode":
        seen = {}
        roundtrips = {}
        for line in out.splitlines():
            if line.startswith("UTF8 "):
                _, i, valid, text = line.split()
                require(int(i) not in seen, "Duplicate UTF8 fixture")
                seen[int(i)] = (int(valid), int(text))
            if line.startswith("ROUNDTRIP "):
                _, i, b, w = line.split()
                require(int(i) not in roundtrips, "Duplicate roundtrip")
                roundtrips[int(i)] = (int(b), int(w))
        require(set(seen) == set(range(len(HEX))), "Missing UTF8 fixture")
        expected = {}
        for i, h in enumerate(HEX):
            data = bytes.fromhex(h)
            try:
                decoded = data.decode("utf-8", errors="strict")
                valid = 1
            except UnicodeDecodeError:
                valid = 0
            text = int(bool(valid and b"\x00" not in data))
            require(seen[i][1] == text, "Text UTF8 oracle")
            if i != 6:
                require(seen[i][0] == valid, "UTF8 oracle")
            else:
                require(seen[i][0] in (0, 1), "NUL observation")
            if text:
                expected[i] = (len(data), len(decoded.encode("utf-16-le")) // 2)
        require(roundtrips == expected, "UTF16 length oracle")
        require(row["checksum"] == n * len(bytes.fromhex(
            "c3a9ceb1e4b8adf09f988065cc81")), "Conversion workload")
        row.update(utf8=seen, roundtrip=roundtrips)
    else:
        for key in ("BUILD_US", "FREE_US", "LOGICAL_BYTES", "BEFORE_RSS_KIB",
                    "AFTER_RSS_KIB", "BEFORE_HWM_KIB", "AFTER_HWM_KIB"):
            row[key.lower()] = int(field(out, key))
            require(row[key.lower()] >= 0, key)
        require(row["after_hwm_kib"] >= row["after_rss_kib"] and
                row["after_hwm_kib"] >= row["before_hwm_kib"], "Memory counters")
        row["rss_delta_kib"] = row["after_rss_kib"] - row["before_rss_kib"]
        if mode in LISTS + HASHES:
            require(row["checksum"] == n*(n+1)//2, "Key checksum")
            require(row["logical_bytes"] == n*4, "Key bytes")
            row["capacity"] = int(field(out, "CAPACITY"))
            require(row["capacity"] >= n or
                    (mode == "rtl-dictionary" and row["capacity"] == -1), "Capacity")
        if mode in LISTS:
            row["sort_us"] = int(field(out, "SORT_US"))
            require(row["sort_us"] >= 0, "Sort time")
        if mode in RESIDENT:
            expected = sum(i % 997 for i in range(1, n+1))
            random_expected = sum(((i*7919) % n + 1) % 997 for i in range(n))
            row.update(random_checksum=int(field(out, "RANDOM_CHECKSUM")),
                       random_us=int(field(out, "RANDOM_US")),
                       destroyed=int(field(out, "DESTROYED")))
            require(row["checksum"] == expected and
                    row["random_checksum"] == random_expected, "Resident checksum")
            require(row["destroyed"] == (0 if mode == "records" else n), "Lifetime")
            require(row["logical_bytes"] == n*8 and row["random_us"] >= 0, "Record size/time")
    (directory / "oracle.json").write_text(json.dumps(row, indent=2))
    return row


class Lab30Tests(unittest.TestCase):
    def check_modes(self, modes, n=1000):
        for mode in modes:
            with self.subTest(mode=mode), tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
                scenario(DEBUG, Path(tmp), mode, n, True)

    def test_sorted_lists_and_binary_search(self):
        self.check_modes(LISTS)

    def test_hash_mutations_and_mixed_lookup(self):
        self.check_modes(HASHES)

    def test_resident_records_objects_identity(self):
        self.check_modes(RESIDENT)

    def test_utf8_strict_text_and_conversion(self):
        self.check_modes(("unicode",))

    def test_single_element_boundaries(self):
        self.check_modes(MODES, 1)
