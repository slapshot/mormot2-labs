"""Shared black-box runner for synthetic standalone laboratory tests."""
import os
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

def require(condition, message):
    if not condition:
        raise AssertionError(message)

def native(binary, directory, args, label, debug=False, expected=0):
    env = os.environ.copy()
    heap = directory / (label + ".heap")
    if debug:
        env["HEAPTRC"] = "log=" + str(heap)
    p = subprocess.run([str(binary), *map(str, args)], cwd=directory,
                       env=env, stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT, text=True, timeout=180)
    (directory / (label + ".log")).write_text(p.stdout)
    require(p.returncode == expected, f"{args}: rc={p.returncode}: {p.stdout}")
    if debug:
        h = heap.read_text() if heap.exists() else p.stdout
        require(re.search(r"\b0 unfreed memory blocks", h), f"HeapTrc: {h}")
    return p.stdout

def field(log, key):
    matches = re.findall(r"^" + re.escape(key) + r" (.+)$", log, re.M)
    require(len(matches) == 1, f"Missing/duplicate {key}: {log}")
    return matches[0].strip()
