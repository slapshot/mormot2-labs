"""External process helpers. No production paths or external network access."""
import os
import re
import tempfile
from contextlib import contextmanager
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

def binary_path(lab):
    return ROOT / "build" / "labs" / lab / lab


@contextmanager
def http_oracle_workspace(prefix):
    evidence = os.environ.get("LAB_HTTP_ORACLE_EVIDENCE")
    if evidence:
        parent = Path(evidence).resolve()
        if not parent.is_relative_to((ROOT / "build" / "evidence").resolve()):
            raise ValueError("LAB_HTTP_ORACLE_EVIDENCE must be within build/evidence")
        parent.mkdir(parents=True, exist_ok=True)
        yield Path(tempfile.mkdtemp(prefix=prefix, dir=parent))
    else:
        with tempfile.TemporaryDirectory(prefix=prefix) as folder:
            yield Path(folder)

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


def request(method, url):
    """Read HTTP error responses as well as successful responses; loopback only."""
    import urllib.error
    import urllib.parse
    import urllib.request
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme != "http" or parsed.hostname != "127.0.0.1":
        raise ValueError("Only loopback HTTP fixtures are allowed")
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    req = urllib.request.Request(url, method=method)
    try:
        with opener.open(req, timeout=1.5) as response:
            return response.status, dict(response.headers), response.read()
    except urllib.error.HTTPError as error:
        with error:
            return error.code, dict(error.headers), error.read()
