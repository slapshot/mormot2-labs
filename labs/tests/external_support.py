"""External process helpers. No production paths or external network access."""
import os
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

def binary_path(lab):
    return ROOT / "build" / "labs" / lab / lab

def heaptrc_environment(log_path):
    env = os.environ.copy()
    env["HEAPTRC"] = f"log={log_path}"
    return env

def read_heaptrc(log_path):
    return log_path.read_text(encoding="utf-8", errors="replace") if log_path.is_file() else ""

def heaptrc_report_clean(report):
    allocated = re.search(r"(?m)^[ \t]*(\d+) memory blocks allocated[ \t]*:", report)
    freed = re.search(r"(?m)^[ \t]*(\d+) memory blocks freed[ \t]*:", report)
    zero = re.search(r"(?m)^[ \t]*0 unfreed memory blocks(?:[ \t]*:[ \t]*0)?[ \t]*\r?$", report)
    return bool("Heap dump by heaptrc unit" in report and allocated and freed
                and allocated.group(1) == freed.group(1) and zero)
