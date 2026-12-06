"""Fixture sintetiche e oracle indipendente per Lab31."""
import gzip
import hashlib
import json
import random
import tempfile
import unittest
from pathlib import Path
from lab_support import ROOT, native, field, require

LAB = "31-compression"
DEBUG = ROOT / "build/labs" / LAB / LAB
RELEASE = ROOT / "build/benchmarks" / LAB / LAB
CODECS = ("synlz", "lizard", "lizard-fast", "lizard-huffman", "deflate-frame", "gzip")
FIXTURES = ("log", "ndjson", "binary", "random")
IDS = dict(synlz=1, lizard=4, **{"lizard-fast": 5, "lizard-huffman": 6,
                               "deflate-frame": 2})


def fixture(kind, n):
    if kind == "random":
        return random.Random(313031).randbytes(n)
    patterns = {
        "log": b"2026-01-02T03:04:05Z INFO sample health=ok count=42\n",
        "ndjson": b'{"agent":"sample","status":"healthy","count":42,"value":12}\n',
        "binary": bytes(range(256)) + b"\x00"*256,
    }
    pattern = patterns[kind]
    return (pattern * ((n + len(pattern)-1)//len(pattern)))[:n]


def sha(data):
    return hashlib.sha256(data).hexdigest()


def scenario(binary, directory, codec, kind, n, debug=False):
    source = fixture(kind, n)
    inp = directory/"input.bin"
    inp.write_bytes(source)
    log = native(binary, directory, (codec,), "run", debug)
    require("PASS Lab 31" in log.splitlines(), "Missing PASS")
    encoded_path, decoded_path = directory/"encoded.bin", directory/"decoded.bin"
    encoded, decoded = encoded_path.read_bytes(), decoded_path.read_bytes()
    require(decoded == source, "Byte oracle")
    row = dict(codec=codec, fixture=kind, original_bytes=n,
               source_sha256=sha(source), encoded_sha256=sha(encoded),
               decoded_sha256=sha(decoded))
    for key in ("ORIGINAL_BYTES", "ENCODED_BYTES", "ALGORITHM_ID", "STORED",
                "ENCODE_US", "DECODE_US", "NEGATIVE_COUNT", "BEFORE_RSS_KIB",
                "AFTER_RSS_KIB", "BEFORE_HWM_KIB", "AFTER_HWM_KIB"):
        observed = int(field(log, key))
        if key == "ORIGINAL_BYTES":
            require(observed == n, "Source size")
        else:
            row[key.lower()] = observed
    require(row["encoded_bytes"] == len(encoded), "Encoded size")
    require(row["encode_us"] >= 0 and row["decode_us"] >= 0, "Timing")
    require(row["after_hwm_kib"] >= row["after_rss_kib"] and
            row["after_hwm_kib"] >= row["before_hwm_kib"], "Memory counters")
    row["rss_delta_kib"] = row["after_rss_kib"] - row["before_rss_kib"]
    if n == 0:
        require(encoded == b"" and row["negative_count"] == 0 and
                row["algorithm_id"] == -1, "Empty sentinel")
    elif codec == "gzip":
        require(gzip.decompress(encoded) == source, "Independent gzip decoder")
        require(row["algorithm_id"] == -1 and row["stored"] == 0 and
                row["negative_count"] == 2, "gzip contract")
    else:
        require(encoded[4] in (0, IDS[codec]) and
                row["algorithm_id"] == encoded[4] and
                row["stored"] == int(encoded[4] == 0), "Frame algorithm")
        require(row["negative_count"] == 3, "Frame negative checks")
        if encoded[4] == 0:
            require(encoded[9:] == source, "Stored frame body")
    row["ratio"] = len(encoded)/n if n else None
    row["encode_mib_s"] = n*1e6/(1024**2*row["encode_us"]) if row["encode_us"] else None
    row["decode_mib_s"] = n*1e6/(1024**2*row["decode_us"]) if row["decode_us"] else None
    (directory/"oracle.json").write_text(json.dumps(row, indent=2))
    # Solo dopo oracle: non esportare centinaia di MiB di fixture ridondanti.
    # Seed, dimensione e digest permettono di rigenerarle.
    for path in (inp, encoded_path, decoded_path):
        path.unlink()
    return row


class Lab31Tests(unittest.TestCase):
    def check(self, kind, n):
        for codec in CODECS:
            with self.subTest(codec=codec, n=n), tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
                scenario(DEBUG, Path(tmp), codec, kind, n, True)

    def test_repetitive_text_roundtrip(self):
        self.check("log", 65536)

    def test_ndjson_and_binary(self):
        self.check("ndjson", 4096)
        self.check("binary", 4096)

    def test_incompressible_and_stored(self):
        self.check("random", 65536)

    def test_empty_and_single_byte(self):
        self.check("log", 0)
        self.check("binary", 1)
