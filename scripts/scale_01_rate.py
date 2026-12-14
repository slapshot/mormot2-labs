"""Bounded local offered-rate HTTP oracle for SCALE-01D5 (stdlib only)."""
import asyncio
import math
import random
import re
import time
from collections import Counter


def zipf_rank(rng, count):
    logn = math.log(count + 1)
    while True:
        k = min(count, int(math.exp(rng.random() * logn)))
        if rng.random() <= 1 / (2 * k * math.log1p(1/k)):
            return k


def percentile(hist, p):
    count = sum(hist.values())
    if not count:
        return None
    rank = math.ceil(count * p / 100)
    for bucket, n in sorted(hist.items()):
        rank -= n
        if rank <= 0:
            return bucket / 10  # ceiling in 0.1ms bins


async def run_rate(port, count, rate, seconds, seed, output, sample, connections=64, host="127.0.0.1"):
    """Absolute scheduled times, bounded queue; never wait for capacity to offer."""
    queue = asyncio.Queue(maxsize=256)
    counts, lat, good_lat, lag = Counter(), Counter(), Counter(), Counter()
    samples = []
    rng = random.Random(seed)
    peak_queue = 0
    in_flight = 0
    done = asyncio.Event()
    started = time.monotonic() + 0.05
    cpu_before = time.process_time()

    async def close(writer):
        if writer is not None:
            writer.close()
            try:
                await asyncio.wait_for(writer.wait_closed(), .2)
            except (OSError, asyncio.TimeoutError):
                pass

    async def read_response(reader):
        raw = await reader.readuntil(b"\r\n\r\n")
        lines = raw[:-4].split(b"\r\n")
        m = re.fullmatch(rb"HTTP/1\.[01] ([0-9]{3})(?: .*)?", lines[0])
        if m is None:
            raise ValueError("Invalid status line")
        status = int(m[1])
        headers = {}
        for line in lines[1:]:
            name, sep, value = line.partition(b":")
            if not sep:
                raise ValueError("Malformed header")
            name = name.lower()
            if name in headers and name in (b"location", b"x-scale-click-id",
                                             b"content-length", b"transfer-encoding"):
                raise ValueError("Duplicate semantic/framing header")
            headers[name] = value.strip()
        closing = headers.get(b"connection", b"").lower() == b"close" or lines[0].startswith(b"HTTP/1.0")
        if b"transfer-encoding" in headers:
            # The lab uses empty/nonstreamed responses. Refuse ambiguous framing.
            if headers[b"transfer-encoding"].lower() != b"chunked" or b"content-length" in headers:
                raise ValueError("Unsupported transfer framing")
            total = 0
            while True:
                size = int((await reader.readuntil(b"\r\n")).split(b";",1)[0].strip(),16)
                if size < 0 or total + size > 65536:
                    raise ValueError("Oversized response")
                if size == 0:
                    while await reader.readuntil(b"\r\n") != b"\r\n":
                        pass
                    break
                data = await reader.readexactly(size + 2)
                if not data.endswith(b"\r\n"):
                    raise ValueError("Bad chunk")
                total += size
        elif b"content-length" in headers:
            size = int(headers[b"content-length"])
            if not 0 <= size <= 65536:
                raise ValueError("Invalid body size")
            await reader.readexactly(size)
        elif closing:
            while await reader.read(4096):
                pass
        else:
            raise ValueError("Unframed keep-alive response")
        return status, headers, closing

    async def worker():
        nonlocal in_flight
        reader, writer = None, None
        try:
            while True:
                job = await queue.get()
                if job is None:
                    queue.task_done()
                    break
                intended, key = job
                in_flight += 1
                try:
                    if time.monotonic() - intended > .025:
                        counts["expired_before_send"] += 1
                        continue
                    async with asyncio.timeout(6):
                        if writer is None:
                            reader, writer = await asyncio.open_connection(host, port)
                        writer.write(f"GET /r/l{key} HTTP/1.1\r\nHost: {host}:{port}\r\nConnection: keep-alive\r\n\r\n".encode("ascii"))
                        await writer.drain()
                        counts["sent"] += 1
                        status, headers, closing = await read_response(reader)
                    bucket = math.ceil((time.monotonic() - intended) * 10000)
                    lat[bucket] += 1
                    target = headers.get(b"location")
                    identity = headers.get(b"x-scale-click-id")
                    if (status == 302 and target == f"https://example.invalid/v1/{key}".encode("ascii")
                            and identity is not None and re.fullmatch(rb"1:[1-9]\d*", identity)):
                        counts["ok"] += 1
                        good_lat[bucket] += 1
                        output.write(f"{int(identity[2:])}\t{key}\n")
                    elif status == 503 and target is None and identity is None:
                        counts["refused"] += 1
                    else:
                        counts["semantic"] += 1
                    if closing:
                        await close(writer)
                        reader, writer = None, None
                except (OSError, asyncio.TimeoutError, asyncio.IncompleteReadError, asyncio.LimitOverrunError):
                    counts["transport"] += 1
                    await close(writer)
                    reader, writer = None, None
                except ValueError:
                    counts["protocol"] += 1
                    await close(writer)
                    reader, writer = None, None
                finally:
                    in_flight -= 1
                    queue.task_done()
        finally:
            await close(writer)

    async def monitor():
        while not done.is_set():
            entry = {"elapsed": time.monotonic()-started, "queue": queue.qsize(),
                     "in_flight": in_flight, "counts": dict(counts)}
            try:
                entry.update(await asyncio.to_thread(sample))
            except Exception as exc:
                entry["sample_error"] = repr(exc)
            samples.append(entry)
            try:
                await asyncio.wait_for(done.wait(), .5)
            except asyncio.TimeoutError:
                pass

    workers = [asyncio.create_task(worker()) for _ in range(connections)]
    sampler = asyncio.create_task(monitor())
    offered = rate * seconds
    try:
        index = 0
        while index < offered:
            now = time.monotonic()
            due = min(offered, max(0, int((now-started)*rate)+1)) if now >= started else 0
            while index < due:
                intended = started + index/rate
                index += 1
                lateness = max(0, time.monotonic()-intended)
                lag[math.ceil(lateness*10000)] += 1
                if lateness > .025:
                    counts["scheduler_drop"] += 1
                    continue
                key = zipf_rank(rng, count)
                try:
                    queue.put_nowait((intended, key))
                    peak_queue = max(peak_queue, queue.qsize())
                except asyncio.QueueFull:
                    counts["queue_drop"] += 1
            if index < offered:
                await asyncio.sleep(max(0, min(.001, started+index/rate-time.monotonic())))
        await asyncio.sleep(max(0, started+seconds-time.monotonic()))
        await asyncio.wait_for(queue.join(), 30)
        drained = time.monotonic()
        for _ in workers:
            await queue.put(None)
        await asyncio.gather(*workers)
    finally:
        done.set()
        for task in workers:
            if not task.done():
                task.cancel()
        await asyncio.gather(*workers, return_exceptions=True)
        await sampler
    failures = sum(counts[k] for k in ("refused","semantic","protocol","transport",
                                       "scheduler_drop","queue_drop","expired_before_send"))
    if counts["ok"] + failures != offered:
        raise RuntimeError("Offered-rate accounting mismatch")
    return {"offered": offered, "offered_rps": rate, "seconds": seconds,
            "seed": seed, "counts": dict(counts), "correct_rps": counts["ok"]/seconds,
            "p50_ms": percentile(lat,50), "p95_ms": percentile(lat,95),
            "p99_ms": percentile(lat,99), "good_p95_ms": percentile(good_lat,95),
            "good_p99_ms": percentile(good_lat,99), "scheduler_p99_ms": percentile(lag,99),
            "queue_peak": peak_queue, "client_drain_seconds": max(0, drained-started-seconds),
            "client_cpu_seconds": time.process_time()-cpu_before,
            "latency_histogram_0p1ms": dict(lat), "good_latency_histogram_0p1ms": dict(good_lat),
            "samples": samples}
