"""TLS loopback: CA privata, oracle Python ssl, lifecycle e validazione."""
import contextlib
import hashlib
import http.client
import http.server
import json
import os
import re
import socket
import ssl
import statistics
import subprocess
import tempfile
import threading
import time
import unittest
from pathlib import Path
from external_support import heaptrc_report_clean, read_heaptrc
from test_lab23f_backup import ROOT, native, field, require

LAB = "33-tls"
DEBUG = ROOT/"build/labs"/LAB/LAB
RELEASE = ROOT/"build/benchmarks"/LAB/LAB
VARIANTS = ("valid", "wrong", "expired", "incomplete")


def openssl(directory, *args):
    p = subprocess.run(["openssl", *args], cwd=directory,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                       env={**os.environ, "LC_ALL": "C"}, timeout=60)
    require(p.returncode == 0, "OpenSSL fixture command failed: "+
            p.stderr.decode(errors="replace")[-2000:])
    return p.stdout


def certificates(directory):
    """Chiavi effimere fuori dagli artefatti; niente trust store globale."""
    directory.chmod(0o700)
    old_umask = os.umask(0o077)
    try:
        for name in ("root","unknown"):
            openssl(directory,"req","-x509","-newkey","rsa:2048","-nodes",
                    "-keyout",name+".key","-out",name+".pem",
                    "-subj","/CN=Lab33 "+name,"-days","3","-sha256",
                    "-addext","basicConstraints=critical,CA:TRUE,pathlen:1",
                    "-addext","keyUsage=critical,keyCertSign,cRLSign")
        openssl(directory,"req","-new","-newkey","rsa:2048","-nodes",
                "-keyout","intermediate.key","-out","intermediate.csr",
                "-subj","/CN=Lab33 Intermediate")
        (directory/"ca.ext").write_text(
            "basicConstraints=critical,CA:TRUE,pathlen:0\n"
            "keyUsage=critical,keyCertSign,cRLSign\n"
            "subjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid,issuer\n")
        openssl(directory,"x509","-req","-in","intermediate.csr",
                "-CA","root.pem","-CAkey","root.key","-set_serial","2",
                "-days","2","-sha256","-extfile","ca.ext","-out","intermediate.pem")
        openssl(directory,"req","-new","-newkey","rsa:2048","-nodes",
                "-keyout","leaf.key","-out","leaf.csr","-subj","/CN=localhost")
        def ext(host):
            return ("basicConstraints=critical,CA:FALSE\n"
                    "keyUsage=critical,digitalSignature,keyEncipherment\n"
                    "extendedKeyUsage=serverAuth\nsubjectAltName=DNS:"+host+"\n"
                    "subjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid,issuer\n")
        for serial, name, host in ((3,"valid","localhost"),(4,"wrong","wrong.example")):
            (directory/(name+".ext")).write_text(ext(host))
            openssl(directory,"x509","-req","-in","leaf.csr","-CA","intermediate.pem",
                    "-CAkey","intermediate.key","-set_serial",str(serial),
                    "-days","1","-sha256","-extfile",name+".ext","-out",name+".pem")
        # Scadenza deterministica, senza sleep o modifica dell'orologio.
        (directory/"issued").mkdir()
        (directory/"index.txt").write_text("")
        (directory/"serial").write_text("1000\n")
        (directory/"ca.cnf").write_text(
            "[ca]\ndefault_ca=local\n[local]\ndatabase=index.txt\n"
            "new_certs_dir=issued\nserial=serial\ncertificate=intermediate.pem\n"
            "private_key=intermediate.key\ndefault_md=sha256\ndefault_days=1\n"
            "policy=policy\nx509_extensions=leaf\n[policy]\ncommonName=supplied\n"
            "[leaf]\n"+ext("localhost"))
        openssl(directory,"ca","-batch","-notext","-config","ca.cnf",
                "-in","leaf.csr","-out","expired.pem",
                "-startdate","20200101000000Z","-enddate","20200102000000Z")
        for name in ("valid","wrong","expired"):
            (directory/(name+"-chain.pem")).write_bytes(
                (directory/(name+".pem")).read_bytes()+
                (directory/"intermediate.pem").read_bytes())
        meta = {}
        for name in ("root","unknown","intermediate","valid","wrong","expired"):
            pem = (directory/(name+".pem")).read_text()
            meta[name] = hashlib.sha256(ssl.PEM_cert_to_DER_cert(pem)).hexdigest()
        return meta
    finally:
        os.umask(old_umask)


def chain(certs, variant):
    return certs/("valid.pem" if variant == "incomplete" else variant+"-chain.pem")


def client_context(certs, ca="root", version=None):
    # PROTOCOL_TLS_CLIENT impone verifica e hostname, CA solo fixture.
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    ctx.load_verify_locations(cafile=str(certs/(ca+".pem")))
    ctx.minimum_version = ssl.TLSVersion.TLSv1_2
    if version is not None:
        ctx.minimum_version = version
        ctx.maximum_version = version
    require(ctx.check_hostname and ctx.verify_mode == ssl.CERT_REQUIRED, "Unsafe context")
    return ctx


def reserve_port():
    # Race bind-to-close inevitabile senza passaggio FD: fallisce esplicitamente
    # se conteso; non si prova un servizio già in ascolto.
    with socket.socket() as sock:
        sock.bind(("127.0.0.1",0))
        return sock.getsockname()[1]


@contextlib.contextmanager
def pascal_server(binary, directory, certs, variant, n, debug=False, transport="tls"):
    directory.mkdir(parents=True, exist_ok=False)
    port = reserve_port()
    heap = directory/"server.heap"
    log = directory/"server.log"
    env = os.environ.copy()
    if debug:
        env["HEAPTRC"] = "log="+str(heap)
    result = {}
    with log.open("wb") as output:
        child = subprocess.Popen([str(binary),"serve",str(port),str(n),transport,
                                  str(chain(certs,variant)),str(certs/"leaf.key")],
                                 cwd=directory,stdin=subprocess.PIPE,stdout=output,
                                 stderr=subprocess.STDOUT,env=env)
        try:
            deadline = time.monotonic()+20
            while True:
                text = log.read_text()
                require(child.poll() is None and time.monotonic()<deadline,
                        "Native server not ready: "+text[-2000:])
                if "READY Lab 33" in text.splitlines():
                    break
                time.sleep(.01)
            if transport == "tls":
                result["openssl_native"] = field(text,"OPENSSL")
            yield port, result
        finally:
            if child.poll() is None:
                try:
                    child.stdin.write(b"stop\n")
                    child.stdin.flush()
                    child.wait(timeout=20)
                except (BrokenPipeError, subprocess.TimeoutExpired):
                    child.kill()
                    child.wait(timeout=10)
            if child.stdin and not child.stdin.closed:
                child.stdin.close()
            text = log.read_text()
            require(child.returncode == 0 and "PASS Lab 33" in text.splitlines(),
                    "Native server shutdown failed: "+text[-2000:])
            result["handled"] = int(field(text,"HANDLED"))
            if debug:
                require(heaptrc_report_clean(read_heaptrc(heap)), "Native server HeapTrc")


class FixtureServer(http.server.ThreadingHTTPServer):
    daemon_threads = True
    def __init__(self, ctx, n):
        self.ctx = ctx
        self.body = b"x"*n
        self.handled = 0
        self.lock = threading.Lock()
        super().__init__(("127.0.0.1",0), FixtureHandler)

    def get_request(self):
        sock, addr = super().get_request()
        sock.settimeout(5)
        try:
            return self.ctx.wrap_socket(sock,server_side=True),addr
        except BaseException:
            sock.close()
            raise


class FixtureHandler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):
        if self.path != "/sample":
            self.send_error(404)
            return
        with self.server.lock:
            self.server.handled += 1
        self.send_response(200)
        self.send_header("Content-Type","application/octet-stream")
        self.send_header("Content-Length",str(len(self.server.body)))
        self.send_header("Connection","close")
        self.end_headers()
        self.wfile.write(self.server.body)
        self.close_connection=True

    def log_message(self,*args):
        pass  # niente request/cert nei log


@contextlib.contextmanager
def python_server(certs, variant, n):
    ctx=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.minimum_version=ssl.TLSVersion.TLSv1_2
    ctx.load_cert_chain(str(chain(certs,variant)),str(certs/"leaf.key"))
    server=FixtureServer(ctx,n)
    thread=threading.Thread(target=server.serve_forever,daemon=True)
    thread.start()
    try:
        yield server
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=10)
        require(not thread.is_alive(),"Python server thread leak")


def native_client(binary, directory, port, n, certs, ca="root", host="localhost",
                  expected=True, debug=False):
    out=native(binary,directory,("client",port,n,certs/(ca+".pem"),host),
               "client",debug)
    require("PASS Lab 33" in out.splitlines(),"Missing client PASS")
    require(field(out,"RESULT")==("accepted" if expected else "rejected"),
            "Unexpected TLS validation result")
    result=dict(openssl_native=field(out,"OPENSSL"),accepted=expected)
    if expected:
        require(int(field(out,"BYTES"))==n,"Client body")
        result["cipher"]=field(out,"CIPHER")
    return result


def percentile(values,p):
    # Nearest rank. Campagna cold >=100, keepalive >=500; no percentile
    # per smoke con pochi campioni.
    if len(values)<100:
        return None
    import math
    return sorted(values)[math.ceil(p*len(values))-1]


def requests(port, certs, transport, version, mode, n, count):
    ctx=client_context(certs,version=version) if transport=="tls" else None
    body=b"x"*n
    samples=[]
    connections=0
    connect_us=[]
    cipher=None
    actual=None
    conn=None
    original_sock=None
    def open_conn():
        nonlocal connections,cipher,actual
        c=(http.client.HTTPSConnection("localhost",port,context=ctx,timeout=5)
           if ctx else http.client.HTTPConnection("127.0.0.1",port,timeout=5))
        t=time.perf_counter_ns()
        try:
            c.connect()
            connect_us.append((time.perf_counter_ns()-t)/1000)
            connections+=1
            if ctx:
                selected=c.sock.version()
                require(actual is None or selected==actual,"Protocol drift")
                actual=selected
                cipher=c.sock.cipher()[0]
            return c
        except BaseException:
            c.close()
            raise
    try:
        if mode=="keepalive":
            conn=open_conn()
            original_sock=conn.sock
        for _ in range(count):
            start=time.perf_counter_ns()
            if mode=="cold":
                conn=open_conn()
            conn.request("GET","/sample",headers={"Connection":
                         "close" if mode=="cold" else "keep-alive"})
            response=conn.getresponse()
            require(response.status==200 and response.read()==body,"HTTP body/status")
            samples.append((time.perf_counter_ns()-start)/1000)
            if mode=="cold":
                conn.close()
                conn=None
            else:
                require(conn.sock is original_sock and original_sock is not None,
                        "Unexpected keepalive reconnect")
    finally:
        if conn is not None:
            conn.close()
    require(connections==(count if mode=="cold" else 1),"Connection count")
    if version is not None:
        require(actual==("TLSv1.2" if version==ssl.TLSVersion.TLSv1_2 else "TLSv1.3"),
                "Negotiated protocol mismatch")
    return dict(transport=transport,mode=mode,bytes=n,requests=count,connections=connections,
                tls_version=actual,cipher=cipher,
                connect_us=connect_us,latency_us=samples,
                p50_us=percentile(samples,.50),p95_us=percentile(samples,.95),
                p99_us=percentile(samples,.99),median_us=statistics.median(samples),
                rps=count*1e6/sum(samples) if sum(samples)>0 else None)


def benchmark_case(binary,directory,certs,transport,version,mode,n,count):
    with pascal_server(binary,directory,certs,"valid",n,transport=transport) as (port,server):
        row=requests(port,certs,transport,version,mode,n,count)
    require(server["handled"]==count,"Native handler count")
    row.update(server)
    (directory/"oracle.json").write_text(json.dumps(row,indent=2))
    return row


class Lab33Tests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.private=tempfile.TemporaryDirectory(dir=ROOT/"build")
        cls.certs=Path(cls.private.name)
        try:
            certificates(cls.certs)
        except BaseException:
            cls.private.cleanup()
            raise

    @classmethod
    def tearDownClass(cls):
        cls.private.cleanup()

    def test_pascal_server_valid_chain_and_hostname(self):
        with tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
            for version in (ssl.TLSVersion.TLSv1_2,ssl.TLSVersion.TLSv1_3):
                with pascal_server(DEBUG,Path(tmp)/version.name,self.certs,"valid",256,True) as (port,s):
                    requests(port,self.certs,"tls",version,"cold",256,2)
                self.assertEqual(s["handled"],2)

    def test_pascal_server_rejected_certificates(self):
        with tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
            for variant,ca in (("valid","unknown"),("wrong","root"),
                               ("expired","root"),("incomplete","root")):
                with self.subTest(variant=variant,ca=ca):
                    with pascal_server(DEBUG,Path(tmp)/(variant+"-"+ca),self.certs,variant,256,True) as (port,s):
                        conn=http.client.HTTPSConnection("localhost",port,
                            context=client_context(self.certs,ca),timeout=5)
                        try:
                            with self.assertRaises(ssl.SSLCertVerificationError):
                                conn.connect()
                        finally:
                            conn.close()
                    self.assertEqual(s["handled"],0)

    def test_pascal_client_valid_chain(self):
        with tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
            with python_server(self.certs,"valid",256) as server:
                native_client(DEBUG,Path(tmp),server.server_port,256,self.certs,debug=True)
                self.assertEqual(server.handled,1)

    def test_pascal_client_rejects_untrusted_and_wrong_certificates(self):
        for variant,ca,host in (("valid","unknown","localhost"),
            ("valid","root","wrong.example"),("wrong","root","localhost"),
            ("expired","root","localhost"),("incomplete","root","localhost")):
            with self.subTest(variant=variant,ca=ca,host=host):
                with tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
                    with python_server(self.certs,variant,256) as server:
                        native_client(DEBUG,Path(tmp),server.server_port,256,self.certs,
                                      ca,host,False,True)
                        self.assertEqual(server.handled,0)

    def test_native_pair_and_keepalive(self):
        with tempfile.TemporaryDirectory(dir=ROOT/"build") as tmp:
            root=Path(tmp)
            (root/"client").mkdir()
            with pascal_server(DEBUG,root/"server",self.certs,"valid",4096,True) as (port,s):
                native_client(DEBUG,root/"client",port,4096,self.certs,debug=True)
                requests(port,self.certs,"tls",ssl.TLSVersion.TLSv1_3,"keepalive",4096,5)
            self.assertEqual(s["handled"],6)
