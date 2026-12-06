"""Oracle HTTP e segnali Linux su processi posseduti dal runner."""
import concurrent.futures
import contextlib
import json
import os
import signal
import socket
import subprocess
import tempfile
import time
import unittest
import urllib.request
import urllib.error
from pathlib import Path
from external_support import heaptrc_report_clean, read_heaptrc
from test_lab23f_backup import ROOT, native, field, require

LAB = "28-linux-lifecycle"
DEBUG = ROOT/"build/labs"/LAB/LAB
RELEASE = ROOT/"build/benchmarks"/LAB/LAB


def until(predicate, timeout=10):
    deadline = time.monotonic()+timeout
    while time.monotonic()<deadline:
        value=predicate()
        if value:
            return value
        time.sleep(.005)
    raise AssertionError("Condition timeout")


def request(port, path):
    # Connessioni distinte, no keep-alive, no proxy di ambiente.
    opener=urllib.request.build_opener(urllib.request.ProxyHandler({}))
    try:
        with opener.open(f"http://127.0.0.1:{port}{path}",timeout=8) as r:
            return r.status,json.loads(r.read())
    except urllib.error.HTTPError as e:
        with e:
            return e.code,json.loads(e.read())


@contextlib.contextmanager
def serving(binary, directory, work_ms, debug=False):
    with socket.socket() as sock:
        sock.bind(("127.0.0.1",0))
        port=sock.getsockname()[1]
    log=directory/"server.log"
    heap=directory/"server.heap"
    env=os.environ.copy()
    if debug:
        env["HEAPTRC"]="log="+str(heap)
    start=time.monotonic_ns()
    with log.open("wb") as out:
        child=subprocess.Popen([str(binary),"serve",str(port),str(work_ms)],
                               stdin=subprocess.DEVNULL,stdout=out,
                               stderr=subprocess.STDOUT,cwd=directory,env=env)
        try:
            def ready():
                require(child.poll() is None,log.read_text())
                return "READY Lab 28" in log.read_text().splitlines()
            until(ready)
            startup_us=(time.monotonic_ns()-start)//1000
            yield child,port,log,startup_us
            require(child.poll()==0,"Server did not terminate normally")
            require("PASS Lab 28" in log.read_text().splitlines(),"Missing completion")
            if debug:
                require(heaptrc_report_clean(read_heaptrc(heap)),
                        "HeapTrc failure")
        finally:
            if child.poll() is None:
                child.kill()
                child.wait(timeout=10)


def scenario(binary,directory,workers,sig=signal.SIGTERM,debug=False,work_ms=1500):
    with serving(binary,directory,work_ms,debug) as (child,port,log,startup_us):
        require(request(port,"/ready")== (200,{"ready":True}),"Initial readiness")
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1,workers)) as pool:
            futures=[pool.submit(request,port,"/work") for _ in range(workers)]
            if workers:
                def admitted():
                    code,state=request(port,"/status")
                    require(code==200,"Status failed")
                    return state["accepted"]==workers and state["finished"]==0
                until(admitted)
            started=time.monotonic_ns()
            child.send_signal(sig)
            if workers:
                until(lambda: f"DRAINING {int(sig)}" in log.read_text().splitlines())
                require(request(port,"/ready")== (503,{"ready":False}),"Readiness during drain")
                require(request(port,"/live")== (200,{"live":True}),"Liveness during drain")
                require(request(port,"/work")== (503,{"error":"not_admitted"}),"Work admitted after drain")
            answers=[f.result(timeout=10) for f in futures]
            require(answers==[(200,{"result":42})]*workers,"Admitted response lost")
            child.wait(timeout=30)
            exit_us=(time.monotonic_ns()-started)//1000
        require(child.returncode==0,log.read_text())
        data=log.read_text()
        require(f"DRAINING {int(sig)}" in data.splitlines(),"Wrong signal")
        result={k.lower():int(field(data,k)) for k in
                ("ACCEPTED","FINISHED","RESPONSES","REJECTED","DRAIN_US","STOP_US")}
        require(result["accepted"]==result["finished"]==result["responses"]==workers,
                "Lifecycle counter mismatch")
        require(result["rejected"]==(1 if workers else 0),"Unexpected rejection count")
        require(0<=result["drain_us"]<=result["stop_us"],"Invalid duration")
        result.update(workers=workers,signal=int(sig),work_ms=work_ms,
                      startup_us=startup_us,exit_us=exit_us,client_responses=len(answers))
        (directory/"oracle.json").write_text(json.dumps(result,indent=2))
    return result


class Lab28LifecycleTests(unittest.TestCase):
    def test_idle_signals_without_stdin(self):
        for sig in (signal.SIGTERM,signal.SIGINT):
            with self.subTest(sig=sig), tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
                scenario(DEBUG,Path(tmp),0,sig,True)

    def test_drain_inflight_and_reject_new_work(self):
        with tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
            scenario(DEBUG,Path(tmp),2,signal.SIGTERM,True)

    def test_invalid_startup(self):
        # Porta non valida: nessun servizio deve essere avviato.
        p=subprocess.run([str(DEBUG),"serve","0","500"],stdin=subprocess.DEVNULL,
                         stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=10)
        self.assertEqual(p.returncode,2)
        self.assertNotIn(b"READY Lab 28",p.stdout)


if __name__=="__main__":
    unittest.main()
