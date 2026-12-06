#!/usr/bin/env bash
# External oracles currently ported to the standalone repository.
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export LAB_BUILD_PROFILE=debug LAB_MEMORY_MANAGER=rtl
for lab in 25-interface-soa 26-observer-websocket 27-security 28-linux-lifecycle 29b3-log-crash 33-tls 34-websocket-async 35-fts5 36-openapi 37-resilience 06-http-routing 12-sqlite-persistence 13-api-contract-v1 14-multiclient 17-http-streaming 30-data-collections 31-compression 23-sqlite-orm 23b-sqlite-read 23c-single-writer 23c2-timed-batch 23d-populated-db 23e-relational-queries 23f-backup-recovery 38-resident-bom 40-hardening; do
  if [[ "${LAB_SKIP_BUILD:-0}" != 1 ]]; then
    bash "$ROOT/scripts/build-labs.sh" "$lab"
  fi
done
cd "$ROOT"
python3 -m unittest discover -s labs/tests -p 'test_lab*.py' -v
echo 'PASS: currently ported external oracles (not full historical integration coverage)'
