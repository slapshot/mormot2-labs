"""Oracle black-box per TSynDaemon: segnali, fork, fault injection, attese.

I processi figli sono posseduti dal runner, con timeout esterno obbligatorio e
cleanup garantito. Solo fixture sintetiche in directory temporanee; loopback
non necessario (nessun ascoltatore di rete in questo lab).
"""
import json
import os
import random
import re
import signal
import subprocess
import tempfile
import time
import unittest
from pathlib import Path
from external_support import heaptrc_report_clean, read_heaptrc
from test_lab23f_backup import ROOT, require, field

LAB = "28b-syndaemon-lifecycle"
DEBUG = ROOT / "build/labs" / LAB / LAB
RELEASE = ROOT / "build/benchmarks" / LAB / LAB
SIG_NUM = {signal.SIGTERM: 15, signal.SIGINT: 2, signal.SIGQUIT: 3, signal.SIGABRT: 6}
CLK_TCK = os.sysconf("SC_CLK_TCK")


def marks(log_text):
    return [line[5:] for line in log_text.splitlines() if line.startswith("MARK ")]


def mark_count(log_text, prefix):
    return sum(1 for m in marks(log_text) if m.startswith(prefix))


def until(predicate, timeout=10):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        value = predicate()
        if value:
            return value
        time.sleep(.005)
    raise AssertionError("Condition timeout")


def proc_stat(pid):
    """(utime+stime ticks, VmRSS kB, Threads) dal kernel, oracle indipendente."""
    stat = Path(f"/proc/{pid}/stat").read_text()
    parts = stat[stat.rindex(")") + 2:].split()
    cpu = int(parts[11]) + int(parts[12])
    status = Path(f"/proc/{pid}/status").read_text()
    rss = int(re.search(r"(?m)^VmRSS:\s+(\d+)", status).group(1))
    threads = int(re.search(r"(?m)^Threads:\s+(\d+)", status).group(1))
    fds = len(list(Path(f"/proc/{pid}/fd").iterdir()))
    return cpu, rss, threads, fds


def run_debug(directory, args, env_extra=None, timeout=60):
    """Processo one-shot con HeapTrc; restituisce (rc, stdout)."""
    heap = directory / "heap.log"
    env = os.environ.copy()
    env["HEAPTRC"] = f"log={heap}"
    env.update(env_extra or {})
    p = subprocess.run([str(DEBUG), *map(str, args)], cwd=directory, env=env,
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                       text=True, timeout=timeout)
    return p.returncode, p.stdout, heap


class Spawned:
    """Figlio posseduto: READY marker, segnali, attesa con timeout, kill -9."""

    def __init__(self, directory, binary, args, env_extra=None):
        self.dir = Path(directory)
        self.log = self.dir / "child.log"
        self.heap = self.dir / "child.heap"
        env = os.environ.copy()
        env["HEAPTRC"] = f"log={self.heap}"
        env.update(env_extra or {})
        self.out = self.log.open("wb")
        self.start = time.monotonic_ns()
        self.p = subprocess.Popen([str(binary), *map(str, args)],
                                  cwd=self.dir, env=env, stdin=subprocess.DEVNULL,
                                  stdout=self.out, stderr=subprocess.STDOUT)
        try:
            until(self.ready, timeout=15)
        except BaseException:
            self.reap()
            raise

    def ready(self):
        require(self.p.poll() is None, self.text())
        return any(l.startswith(("READY", "lab28b State")) for l in self.text().splitlines())

    def text(self):
        self.out.flush()
        return self.log.read_text(errors="replace")

    def signal(self, sig):
        self.sent = time.monotonic_ns()
        self.p.send_signal(sig)

    def wait(self, timeout=10):
        try:
            rc = self.p.wait(timeout=timeout)
            self.exit_us = (time.monotonic_ns() - self.sent) // 1000
            return rc
        except subprocess.TimeoutExpired:
            return None

    def reap(self):
        if self.p.poll() is None:
            self.p.kill()
            self.p.wait(timeout=10)
        self.out.close()

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.reap()
        return False


class Lab28BSynDaemonTests(unittest.TestCase):
    def test_c01_c02_ordinary_run_and_double_stop(self):
        with tempfile.TemporaryDirectory(dir=ROOT / "build") as tmp:
            tmp = Path(tmp)
            work, pid = tmp / "work", tmp / "pid"
            work.mkdir(); pid.mkdir()
            with Spawned(tmp, DEBUG, ["daemon", str(work) + "/", str(pid) + "/", "--run"]) as child:
                child.signal(signal.SIGTERM)
                rc = child.wait(timeout=20)
                text = child.text()
            require(rc == 0, f"exit {rc}: {text}")
            require(mark_count(text, "DAEMON_START") == 1, text)
            require(mark_count(text, "RUNTIME_READY") == 1, text)
            require(mark_count(text, "DAEMON_STOP sig=") == 2,
                    f"C02: Stop twice (run + Destroy): {text}")
            require(mark_count(text, "DAEMON_STOP_NOOP") == 1, text)
            require(mark_count(text, "SETTINGS_DESTROYED") == 1, text)
            require(marks(text).index("DAEMON_START") <
                    marks(text).index("DAEMON_STOP sig=15"), text)
            require(heaptrc_report_clean(read_heaptrc(child.heap)), "HeapTrc")

    def test_c03_partial_startup_fault(self):
        for fault in (0, 1, 2):
            with self.subTest(fault=fault), \
                 tempfile.TemporaryDirectory(dir=ROOT / "build") as tmp:
                tmp = Path(tmp)
                work, pid = tmp / "work", tmp / "pid"
                work.mkdir(); pid.mkdir()
                rc, out, heap = run_debug(
                    tmp, ["daemon", str(work) + "/", str(pid) + "/", "--run"],
                    env_extra={"LAB28B_FAULT": str(fault)})
                require(rc == 1, f"fault {fault}: exit {rc}: {out}")
                require(mark_count(out, "ACQUIRED") == fault, out)
                require(mark_count(out, "PARTIAL_RELEASE") == fault, out)
                require(mark_count(out, "FAULT_POINT") == 1, out)
                require(mark_count(out, "DAEMON_START_FAILED") == 1, out)
                require(mark_count(out, "DAEMON_STOP sig=") >= 1, out)
                require(heaptrc_report_clean(read_heaptrc(heap)),
                        f"HeapTrc fault {fault}")

    def test_c04_destroy_only_process(self):
        with tempfile.TemporaryDirectory(dir=ROOT / "build") as tmp:
            tmp = Path(tmp)
            rc, out, heap = run_debug(tmp, ["destroy-only", tmp])
            require(rc == 0, out)
            require(mark_count(out, "DAEMON_START") == 0, out)
            require(mark_count(out, "DAEMON_STOP sig=") == 1, out)
            require(mark_count(out, "DAEMON_STOP_NOOP") == 1, out)
            require(mark_count(out, "SETTINGS_DESTROYED") == 1, out)
            require(heaptrc_report_clean(read_heaptrc(heap)), "HeapTrc")

    def test_c07_posix_signals(self):
        results = {}
        for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGQUIT, signal.SIGABRT):
            with self.subTest(sig=sig), \
                 tempfile.TemporaryDirectory(dir=ROOT / "build") as tmp:
                tmp = Path(tmp)
                work, pid = tmp / "work", tmp / "pid"
                work.mkdir(); pid.mkdir()
                with Spawned(tmp, DEBUG, ["daemon", str(work) + "/", str(pid) + "/", "--run"]) as child:
                    child.signal(sig)
                    rc = child.wait(timeout=20)
                    text = child.text()
                require(rc == 0,
                        f"C07 sig {int(sig)}: exit {rc} (TSynDaemon tratta tutti "
                        f"i segnali intercettati come arresto): {text}")
                require(f"DAEMON_STOP sig={SIG_NUM[sig]}" in text, text)
                require(mark_count(text, "RUNTIME_STOPPED") == 1, text)
                require(heaptrc_report_clean(read_heaptrc(child.heap)),
                        f"HeapTrc sig {int(sig)}")
                results[str(int(sig))] = {"exit": rc, "stop_us": child.exit_us}
        (ROOT / "build" / "lab28b-c07-signals.json").write_text(
            json.dumps(results, indent=2))

    def test_c09_fork_session_pidfile_and_kill(self):
        with tempfile.TemporaryDirectory(dir=ROOT / "build") as tmp:
            tmp = Path(tmp)
            work, pid = tmp / "work", tmp / "pid"
            work.mkdir(); pid.mkdir()
            # Trailing separator: ModeDaemon derives the log folder as
            # WorkDir + 'logs'.
            work_s, pid_s = str(work) + "/", str(pid) + "/"
            heap = tmp / "fork.heap"
            env = os.environ.copy()
            env["HEAPTRC"] = f"log={heap}"
            # Finding LAB28B-F2: the forked child keeps the inherited
            # stdout/stderr descriptors (CleanAfterFork Close() is ineffective
            # on never-used FPC textrecs and stderr is never reopened), so a
            # PIPE capture would block until the daemon exits. Capture to a
            # file instead; the parent itself exits promptly via fpExit(0).
            with (tmp / "parent.out").open("wb") as parent_out:
                parent = subprocess.Popen(
                    [str(DEBUG), "daemon", work_s, pid_s, "--fork"], cwd=tmp,
                    env=env, stdin=subprocess.DEVNULL, stdout=parent_out,
                    stderr=subprocess.STDOUT)
                require(parent.wait(timeout=30) == 0,
                        f"fork parent exit {parent.returncode}")
            pidfiles = until(lambda: list(pid.iterdir()), timeout=10)
            require(len(pidfiles) == 1, f"pid files: {pidfiles}")
            child_pid = int(pidfiles[0].read_text().strip())
            evidence = {"pid": child_pid}
            try:
                proc = Path(f"/proc/{child_pid}")
                until(lambda: proc.is_dir(), timeout=10)
                stat = (proc / "stat").read_text()
                parts = stat[stat.rindex(")") + 2:].split()
                session = int(parts[3])
                require(session == child_pid,
                        f"C09: fpSetSID expected new session, got {session}")
                cwd = os.readlink(f"/proc/{child_pid}/cwd")
                require(cwd == "/", f"C09: chdir('/') after fork, got {cwd}")
                umask = re.search(r"(?m)^Umask:\s+(\d+)",
                                  (proc / "status").read_text()).group(1)
                require(umask == "0000",
                        f"C09: fpUMask(0) observed as Umask={umask}")
                for fd in (0, 1, 2):
                    evidence[f"fd{fd}"] = os.readlink(f"/proc/{child_pid}/fd/{fd}")
                evidence["fd1_fd2_detached"] = (
                    evidence["fd1"] == "/dev/null" and evidence["fd2"] == "/dev/null")
                state = subprocess.run(
                    [str(DEBUG), "daemon", work_s, pid_s, "--state"], cwd=tmp,
                    stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT, timeout=30)
                require(state.returncode == 4,
                        f"C09: state running exit={state.returncode} "
                        f"(ord(ssRunning)=4 atteso): {state.stdout}")
                twice = subprocess.run(
                    [str(DEBUG), "daemon", work_s, pid_s, "--fork"], cwd=tmp,
                    stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT, text=True, timeout=30)
                require(twice.returncode == 1 and "already forked" in twice.stdout,
                        f"C09: double fork rejected: {twice.stdout}")
                killed = subprocess.run(
                    [str(DEBUG), "daemon", work_s, pid_s, "--kill"], cwd=tmp,
                    stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT, text=True, timeout=60)
                require(killed.returncode == 0, f"C09 kill: {killed.stdout}")
                until(lambda: not proc.is_dir(), timeout=15)
                require(not list(pid.iterdir()), "C09: pid file left behind")
                stopped = subprocess.run(
                    [str(DEBUG), "daemon", work_s, pid_s, "--state"], cwd=tmp,
                    stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT, timeout=30)
                require(stopped.returncode == 1,
                        f"C09: state stopped exit={stopped.returncode}")
                logs = list((work / "logs").glob("*.log"))
                require(logs, "C09: forked child produced no log")
                content = "\n".join(l.read_text(errors="replace") for l in logs)
                require("Start lab28b /fork" in content, content[-2000:])
                require("Stop /fork from Sig=15" in content, content[-2000:])
                require(heaptrc_report_clean(read_heaptrc(heap)),
                        "C09: forked child HeapTrc")
                evidence.update(state_running=4, state_stopped=1,
                                double_fork_exit=1, kill_exit=0)
            finally:
                if Path(f"/proc/{child_pid}").is_dir():
                    os.kill(child_pid, signal.SIGKILL)
                (ROOT / "build" / "lab28b-c09-fork.json").write_text(
                    json.dumps(evidence, indent=2))

    def test_c10_wait_modes_resource_use(self):
        require(RELEASE.is_file(), f"Missing benchmark build: {RELEASE}")
        summary = {}
        for mode in ("sync", "futex"):
            samples = []
            for _ in range(3):
                with tempfile.TemporaryDirectory(dir=ROOT / "build") as tmp:
                    with Spawned(tmp, RELEASE, ["idle", mode]) as child:
                        cpu0, rss, threads, fds = proc_stat(child.p.pid)
                        time.sleep(3.0)
                        cpu1, rss, threads, fds = proc_stat(child.p.pid)
                        child.signal(signal.SIGTERM)
                        rc = child.wait(timeout=10)
                        text = child.text()
                    require(rc == 0, f"C10 {mode}: exit {rc}: {text}")
                    line = [l for l in text.splitlines()
                            if l.startswith("IDLE_EXIT")][0]
                    samples.append({
                        "cpu_ms_idle": round((cpu1 - cpu0) * 1000 / CLK_TCK, 3),
                        "rss_kb": rss, "threads": threads, "fds": fds,
                        "stop_latency_us": child.exit_us,
                        "reported": dict(kv.split("=") for kv in line.split()[1:])})
            ordered = sorted(s["cpu_ms_idle"] for s in samples)
            summary[mode] = {
                "samples": samples,
                "median_cpu_ms_idle": ordered[len(ordered) // 2],
                "median_stop_latency_us":
                    sorted(s["stop_latency_us"] for s in samples)[1]}
        (ROOT / "build" / "lab28b-c10-wait.json").write_text(
            json.dumps(summary, indent=2))
        for mode in ("sync", "futex"):
            require(summary[mode]["median_stop_latency_us"] < 2_000_000,
                    f"C10 {mode}: stop latency beyond 2s")

    def _logspin_trial(self, tmp, args, sig, env_extra=None, timeout=10):
        child = Spawned(tmp, DEBUG, args, env_extra)
        try:
            time.sleep(random.uniform(.05, 1.0))
            child.signal(sig)
            rc = child.wait(timeout=timeout)
            text = child.text()
            if rc is None:
                outcome = "TIMEOUT"
            elif rc == 0 and "LOGSPIN_EXIT" in text:
                outcome = "CLEAN"
            elif rc < 0:
                outcome = f"CRASHED_sig{-rc}"
            else:
                outcome = f"EXIT_{rc}"
            # Positive control: the in-handler DoLog line proves the risky
            # path was actually exercised when a log callback is installed.
            logged = any("SynDaemonIntercepted" in f.read_text(errors="replace")
                         for f in Path(tmp).glob("*-labdaemonlog.log"))
            return outcome, logged, text
        finally:
            child.reap()

    def test_c08_signal_handler_logging(self):
        random.seed(28028)
        results = {"control_nil": [], "term_with_log": [], "quit_with_log": [],
                   "daemon_worker_log": []}
        # Controllo: callback nil (Log vuoto) deve essere sempre pulito.
        for _ in range(3):
            with tempfile.TemporaryDirectory(dir=ROOT / "build") as tmp:
                outcome, logged, text = self._logspin_trial(
                    tmp, ["logspin", "nil", tmp], signal.SIGTERM)
                results["control_nil"].append(outcome)
                require(outcome == "CLEAN", f"C08 control: {outcome}: {text}")
        # SIGTERM con callback TSynLog.DoLog attivo nel signal handler.
        # Oracle: nessun TIMEOUT/CRASH (deadlock riprodotto => FAIL);
        # la riga del handler viene contata: la sua perdita silenziosa e'
        # il finding LAB28B-F3 (in-handler DoLog non async-signal-safe).
        for _ in range(60):
            with tempfile.TemporaryDirectory(dir=ROOT / "build") as tmp:
                outcome, logged, text = self._logspin_trial(
                    tmp, ["logspin", "log", tmp], signal.SIGTERM)
                results["term_with_log"].append([outcome, logged])
        # SIGQUIT: livello sllExceptionOS, percorso di flush nel handler.
        for _ in range(30):
            with tempfile.TemporaryDirectory(dir=ROOT / "build") as tmp:
                outcome, logged, text = self._logspin_trial(
                    tmp, ["logspin", "log", tmp], signal.SIGQUIT)
                results["quit_with_log"].append([outcome, logged])
        # TSynDaemon reale con worker thread che logga e handler logging attivo.
        for _ in range(20):
            with tempfile.TemporaryDirectory(dir=ROOT / "build") as tmp:
                tmp = Path(tmp)
                work, pid = tmp / "work", tmp / "pid"
                work.mkdir(); pid.mkdir()
                child = Spawned(tmp, DEBUG, ["daemon", str(work) + "/", str(pid) + "/", "--run"],
                                env_extra={"LAB28B_LOGSPIN": "1",
                                           "LAB28B_HANDLERLOG": "1"})
                try:
                    time.sleep(random.uniform(.05, 1.0))
                    child.signal(signal.SIGTERM)
                    rc = child.wait(timeout=10)
                    text = child.text()
                    if rc is None:
                        outcome = "TIMEOUT"
                    elif rc == 0 and "PASS Lab 28B daemon" in text:
                        outcome = "CLEAN"
                    elif rc < 0:
                        outcome = f"CRASHED_sig{-rc}"
                    else:
                        outcome = f"EXIT_{rc}"
                    logged = any(
                        "SynDaemonIntercepted" in f.read_text(errors="replace")
                        for f in (work / "logs").glob("*.log"))
                    results["daemon_worker_log"].append([outcome, logged])
                finally:
                    child.reap()
        (ROOT / "build" / "lab28b-c08-results.json").write_text(
            json.dumps(results, indent=2))
        # Finding LAB28B-F3: perdita silenziosa della riga del handler.
        for key in ("term_with_log", "quit_with_log", "daemon_worker_log"):
            lost = sum(1 for o, l in results[key] if o == "CLEAN" and not l)
            results[key + "_handler_line_lost"] = f"{lost}/{len(results[key])}"
        (ROOT / "build" / "lab28b-c08-results.json").write_text(
            json.dumps(results, indent=2))
        for key in ("term_with_log", "quit_with_log", "daemon_worker_log"):
            outcomes = [o[0] for o in results[key]]
            require(all(o == "CLEAN" for o in outcomes),
                    f"C08 {key}: esiti non puliti {outcomes} — "
                    f"finding async-signal-safety riprodotto, vedere evidenza")


if __name__ == "__main__":
    unittest.main()
