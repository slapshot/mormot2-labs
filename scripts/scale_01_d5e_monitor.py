#!/usr/bin/env python3
"""Low-overhead Linux procfs monitor for the SCALE-01D5E server process."""
import argparse
import datetime
import json
import os
import pathlib
import time


def read_status(pid):
    result = {}
    path = pathlib.Path(f"/proc/{pid}/status")
    for line in path.read_text().splitlines():
        key, _, value = line.partition(":")
        if key in ("VmRSS", "VmHWM", "VmSize", "Threads"):
            fields = value.split()
            result[key] = int(fields[0]) if fields else 0
    return result


def read_io(pid):
    result = {}
    for line in pathlib.Path(f"/proc/{pid}/io").read_text().splitlines():
        key, value = line.split(":", 1)
        if key in ("rchar", "wchar", "syscr", "syscw", "read_bytes",
                   "write_bytes", "cancelled_write_bytes"):
            result[key] = int(value.strip())
    return result


def read_cpu(pid):
    raw = pathlib.Path(f"/proc/{pid}/stat").read_text()
    fields = raw[raw.rfind(")") + 2:].split()
    return {
        "utime_ticks": int(fields[11]),
        "stime_ticks": int(fields[12]),
        "minflt": int(fields[7]),
        "majflt": int(fields[9]),
    }


def read_diskstats():
    result = {}
    for line in pathlib.Path("/proc/diskstats").read_text().splitlines():
        fields = line.split()
        if len(fields) >= 14:
            name = fields[2]
            result[name] = {
                "reads_completed": int(fields[3]),
                "sectors_read": int(fields[5]),
                "read_ms": int(fields[6]),
                "writes_completed": int(fields[7]),
                "sectors_written": int(fields[9]),
                "write_ms": int(fields[10]),
                "io_in_progress": int(fields[11]),
                "io_ms": int(fields[12]),
                "weighted_io_ms": int(fields[13]),
            }
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pid", type=int)
    parser.add_argument("output", type=pathlib.Path)
    parser.add_argument("--interval", type=float, default=0.5)
    args = parser.parse_args()
    if args.pid <= 1 or args.interval < 0.1:
        raise SystemExit("Invalid PID or sampling interval")

    samples = []
    errors = []
    started = time.monotonic()
    ticks = os.sysconf("SC_CLK_TCK")
    while pathlib.Path(f"/proc/{args.pid}").exists():
        try:
            samples.append({
                "utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
                "elapsed_seconds": time.monotonic() - started,
                "cpu": read_cpu(args.pid),
                "memory": read_status(args.pid),
                "io": read_io(args.pid),
                "diskstats": read_diskstats(),
            })
        except (OSError, ValueError, IndexError) as exc:
            errors.append(repr(exc))
        time.sleep(args.interval)

    report = {
        "pid": args.pid,
        "interval_seconds": args.interval,
        "clock_ticks_per_second": ticks,
        "samples": samples,
        "errors": errors,
        "sample_count": len(samples),
        "finished_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    temporary = args.output.with_suffix(args.output.suffix + ".tmp")
    temporary.write_text(json.dumps(report, separators=(",", ":")) + "\n")
    temporary.replace(args.output)
    print(f"D5E server monitor: {len(samples)} samples, {len(errors)} errors")
    return 0 if samples and not errors else 2


if __name__ == "__main__":
    raise SystemExit(main())
