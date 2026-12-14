#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BRANCH="feature/lab-scale-01-02"
MORMOT_DIR="${MORMOT_DIR:-$HOME/MyProjects/Dev-Projects/pascal/mORMot2-upstream}"
MORMOT_SHA="18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff"
CLIENT_IP="${SCALE_D5E_CLIENT_IP:?Set SCALE_D5E_CLIENT_IP to the private LAN IPv4 of the load generator}"
PORT="18080"
COUNT="1000000"
WORKERS="4"
AUTO_CLIENT="${SCALE_D5E_AUTO_CLIENT:-0}"
CLIENT_USER="${SCALE_D5E_CLIENT_USER:-}"
REMOTE=""
REMOTE_DIR=""
REMOTE_OUT=""
CLIENT_ARCHIVE=""

cd "$ROOT"
echo "===== SCALE-01D5E SERVER PREFLIGHT ====="
test "$(git branch --show-current)" = "$BRANCH"
test -z "$(git status --porcelain)"
echo "HEAD: $(git rev-parse --short HEAD)"
test "$(git -C "$MORMOT_DIR" rev-parse HEAD)" = "$MORMOT_SHA"
test -z "$(git -C "$MORMOT_DIR" status --porcelain)"
test "$(fpc -iV)" = "3.2.5"
python3 --version
python3 - <<'PY'
from pathlib import Path
for name in ("scale_01_rate.py", "scale_01_d5e_client.py",
             "scale_01_d5e_monitor.py", "verify_scale_01_d5e.py"):
    path = Path("scripts") / name
    compile(path.read_text(), str(path), "exec")
    print("PYTHON SYNTAX PASS:", path)
PY
bash -n "$ROOT/scripts/run_scale_01_d5e_server.sh"

python3 - <<'PY'
import ctypes
lib = ctypes.CDLL("libsqlite3.so.0")
lib.sqlite3_libversion.restype = ctypes.c_char_p
lib.sqlite3_sourceid.restype = ctypes.c_char_p
version = lib.sqlite3_libversion().decode()
source = lib.sqlite3_sourceid().decode()
print("SQLite:", version)
print("Source ID:", source)
assert version == "3.54.1", f"Unexpected SQLite version: {version}"
expected_source_hash = "555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1"
source_parts = source.split()
assert len(source_parts) == 3, f"Unexpected SQLite source ID format: {source!r}"
source_hash = source_parts[-1]
assert source_hash == expected_source_hash, (
    f"Unexpected SQLite source hash: {source_hash}; expected {expected_source_hash}"
)
print("PASS: dynamic SQLite 3.54.1 alt1")
PY

SERVER_IP="$(ip -4 route get "$CLIENT_IP" | awk '{for (i=1;i<=NF;i++) if ($i=="src") {print $(i+1); exit}}')"
python3 - "$SERVER_IP" <<'PY'
import ipaddress
import sys
address = ipaddress.ip_address(sys.argv[1])
if not address.is_private or address.is_unspecified:
    raise SystemExit("STOP: server bind address must be a private LAN IPv4")
PY
if ss -lntH | awk -v p=":$PORT" '$4 ~ (p "$") {found=1} END {exit !found}'; then
    echo "STOP: TCP port $PORT already listening"
    exit 1
fi

FREE_KIB="$(df -Pk "$ROOT" | awk 'NR==2 {print $4}')"
(( FREE_KIB >= 3 * 1024 * 1024 )) || {
    echo "STOP: less than 3 GiB free"
    exit 1
}
RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)"
RUN_DIR="$ROOT/build/evidence/SCALE-01D5E-server-$RUN_ID"
mkdir -p "$RUN_DIR"
archive_on_exit() {
    local rc=$?
    if [[ -d "$RUN_DIR" && ! -f "$RUN_DIR.tar.xz" ]]; then
        printf 'launcher_exit_code=%s\n' "$rc" > "$RUN_DIR/launcher-exit.txt"
        tar -cJf "$RUN_DIR.tar.xz" -C "$(dirname "$RUN_DIR")" "$(basename "$RUN_DIR")" || true
        if [[ -f "$RUN_DIR.tar.xz" ]]; then sha256sum "$RUN_DIR.tar.xz" > "$RUN_DIR.tar.xz.sha256"; fi
        echo "FAILURE_EVIDENCE=$RUN_DIR.tar.xz"
    fi
}
trap archive_on_exit EXIT

export MORMOT_DIR
export LAB_MORMOT_SHA="$MORMOT_SHA"
export LAB_SQLITE_MODE=dynamic
export FPC_BIN=fpc
export LAB_BUILD_PROFILE=benchmark
export LAB_MEMORY_MANAGER=rtl

echo "===== BUILD RTL RELEASE ====="
if ! bash "$ROOT/scripts/build-labs.sh" scale-01-vertical > "$RUN_DIR/build.log" 2>&1; then
    cat "$RUN_DIR/build.log"
    echo "STOP: RTL release build failed; failure evidence will be archived"
    exit 1
fi
cat "$RUN_DIR/build.log"

BIN="$ROOT/build/benchmarks/scale-01-vertical/scale-01-vertical"
test -x "$BIN"
if [[ "$AUTO_CLIENT" == "1" ]]; then
    [[ -n "$CLIENT_USER" ]] || {
        echo "STOP: set SCALE_D5E_CLIENT_USER for automatic remote execution"
        exit 1
    }
    REMOTE="$CLIENT_USER@$CLIENT_IP"
    SSH_CONTROL="/tmp/scale-01-d5e-$UID-$RUN_ID-%C"
    SSH_OPTS=(-o ControlMaster=auto -o ControlPersist=900 -o ControlPath="$SSH_CONTROL")
    echo "===== REMOTE CLIENT PREFLIGHT ====="
    ssh "${SSH_OPTS[@]}" "$REMOTE" 'python3 -c "import sys; assert sys.version_info >= (3,11); print(sys.version)"'
    ssh "${SSH_OPTS[@]}" "$REMOTE" 'mkdir -p ~/scale-01-d5e'
    scp -o ControlMaster=auto -o ControlPersist=900 -o ControlPath="$SSH_CONTROL" "$ROOT/scripts/scale_01_rate.py" "$ROOT/scripts/scale_01_d5e_client.py" "$REMOTE:~/scale-01-d5e/"
    REMOTE_HOME="$(ssh "${SSH_OPTS[@]}" "$REMOTE" 'printf %s "$HOME"')"
    REMOTE_DIR="$REMOTE_HOME/scale-01-d5e"
    ssh "${SSH_OPTS[@]}" "$REMOTE" "python3 -m py_compile '$REMOTE_DIR/scale_01_rate.py' '$REMOTE_DIR/scale_01_d5e_client.py'"
    REMOTE_OUT="$REMOTE_DIR/run-$RUN_ID"
fi
printf '%s\n' "$SERVER_IP" > "$RUN_DIR/server-ip.txt"
printf '%s\n' "$CLIENT_IP" > "$RUN_DIR/client-ip.txt"
printf '%s\n' "$PORT" > "$RUN_DIR/server-port.txt"
{
    echo "campaign=SCALE-01D5E"
    echo "branch=$BRANCH"
    echo "commit=$(git rev-parse HEAD)"
    echo "mormot2=$MORMOT_SHA"
    echo "fpc=$(fpc -iV)"
    echo "sqlite=3.54.1"
    echo "sqlite_source_id=555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1"
    echo "server_ip=$SERVER_IP"
    echo "client_ip=$CLIENT_IP"
    echo "port=$PORT"
    echo "catalog_count=$COUNT"
    echo "allocator=rtl"
    echo "lock=rw"
    echo "analytics=durable"
    echo "wait=poll"
    echo "response=deferred"
    echo "workers=$WORKERS"
} > "$RUN_DIR/manifest.txt"

FIFO="$RUN_DIR/server.stdin"
mkfifo "$FIFO"
exec 3<>"$FIFO"

echo "===== START SERVER ====="
"$BIN" serve "$PORT" 1 "$WORKERS" resident "$COUNT" \
    "$RUN_DIR/links.db" new baseline async rw durable \
    "$RUN_DIR/clicks.db" 4096 poll deferred "$SERVER_IP" \
    < "$FIFO" > "$RUN_DIR/server.log" 2>&1 &
SERVER_PID=$!

python3 "$ROOT/scripts/scale_01_d5e_monitor.py" \
    "$SERVER_PID" "$RUN_DIR/server-monitor.json" --interval 0.5 &
MONITOR_PID=$!

cleanup() {
    if [[ -n "${SERVER_PID:-}" ]] && kill -0 "$SERVER_PID" 2>/dev/null; then
        printf '\n' >&3 2>/dev/null || true
        wait "$SERVER_PID" || true
    fi
    if [[ -n "${MONITOR_PID:-}" ]]; then
        wait "$MONITOR_PID" || true
    fi
    exec 3>&- 2>/dev/null || true
    rm -f "${FIFO:-}"
    archive_on_exit
}
trap cleanup EXIT INT TERM

READY=0
for _ in $(seq 1 300); do
    if grep -q "^READY scale-01 $PORT " "$RUN_DIR/server.log"; then
        READY=1
        break
    fi
    if ! kill -0 "$SERVER_PID" 2>/dev/null; then
        echo "STOP: server exited during startup"
        cat "$RUN_DIR/server.log"
        exit 1
    fi
    sleep 1
done
if [[ "$READY" != 1 ]]; then
    echo "STOP: server readiness timeout"
    tail -100 "$RUN_DIR/server.log"
    exit 1
fi

python3 - "$SERVER_IP" "$PORT" <<'PY'
import http.client
import sys
host, port = sys.argv[1], int(sys.argv[2])
for path, expected in (("/health", b"alive"), ("/ready", b"ready")):
    conn = http.client.HTTPConnection(host, port, timeout=5)
    conn.request("GET", path)
    response = conn.getresponse()
    body = response.read()
    conn.close()
    if response.status != 200 or body != expected:
        raise SystemExit(f"FAIL {path}: HTTP {response.status} {body!r}")
    print(f"PASS {path}: HTTP 200")
PY

echo "===== D5E SERVER READY ====="
echo "SERVER_IP=$SERVER_IP"
echo "CLIENT_IP=$CLIENT_IP"
echo "PORT=$PORT"
echo "RUN_DIR=$RUN_DIR"
echo "PID=$SERVER_PID"
echo "LOG=$RUN_DIR/server.log"
echo "MONITOR=$RUN_DIR/server-monitor.json"
if command -v ufw >/dev/null 2>&1; then
    echo "Firewall note: if UFW is active, allow only:"
    echo "  sudo ufw allow from $CLIENT_IP to any port $PORT proto tcp"
fi
if [[ "$AUTO_CLIENT" == "1" ]]; then
    echo "===== REMOTE D5E FULL CAMPAIGN ====="
    set +e
    ssh "${SSH_OPTS[@]}" "$REMOTE" "python3 '$REMOTE_DIR/scale_01_d5e_client.py' --host '$SERVER_IP' --port '$PORT' --full --output '$REMOTE_OUT'"
    CLIENT_RC=$?
    set -e
    echo "REMOTE_CLIENT_EXIT=$CLIENT_RC"
    if scp -o ControlMaster=auto -o ControlPersist=900 -o ControlPath="$SSH_CONTROL" "$REMOTE:$REMOTE_OUT.tar.xz" "$REMOTE:$REMOTE_OUT.tar.xz.sha256" "$RUN_DIR/"; then
        CLIENT_ARCHIVE="$RUN_DIR/$(basename "$REMOTE_OUT").tar.xz"
        echo "CLIENT_ARCHIVE=$CLIENT_ARCHIVE"
    else
        echo "WARNING: client archive transfer failed; server evidence will still be preserved"
    fi
    ssh "${SSH_OPTS[@]}" -O exit "$REMOTE" >/dev/null 2>&1 || true
else
    echo "Run the D5E client from the second LAN host now."
    echo "Press ENTER here only after the client has finished."
    read -r _
fi

echo "===== GRACEFUL SERVER SHUTDOWN ====="
printf '\n' >&3
wait "$SERVER_PID"
SERVER_PID=""
wait "$MONITOR_PID" || true
MONITOR_PID=""
exec 3>&-
rm -f "$FIFO"

echo "===== SERVER FINAL METRICS ====="
grep -A100 -E '^(DEFERRED_FINAL|ANALYTICS_FINAL)$' "$RUN_DIR/server.log" || true

ARCHIVE="$RUN_DIR.tar.xz"
tar -cJf "$ARCHIVE" -C "$(dirname "$RUN_DIR")" "$(basename "$RUN_DIR")"
sha256sum "$ARCHIVE" | tee "$ARCHIVE.sha256"
echo "SERVER_EVIDENCE=$RUN_DIR"
echo "SERVER_ARCHIVE=$ARCHIVE"
echo "SERVER_CHECKSUM=$ARCHIVE.sha256"
if [[ -n "$CLIENT_ARCHIVE" && -f "$CLIENT_ARCHIVE" ]]; then
    echo "===== INDEPENDENT D5E VERIFICATION ====="
    set +e
    python3 "$ROOT/scripts/verify_scale_01_d5e.py" --server-dir "$RUN_DIR" --client-archive "$CLIENT_ARCHIVE"
    VERIFY_RC=$?
    set -e
    echo "D5E_VERIFY_EXIT=$VERIFY_RC"
fi
echo "===== D5E SERVER STOPPED ====="
trap - EXIT INT TERM
