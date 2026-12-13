#!/usr/bin/env bash
# Starts a fresh local gnodev chain with the counter realm and runs the
# kosmos_dart tests tagged gnodev against it: reads, then a MsgSend and a
# MsgCall signed and broadcast by the SDK. Fails on the first failing test.
#
# Usage: packages/kosmos_dart/integration/test_against_gnodev.sh
# Requires gnodev, curl and dart. Uses port 26758 unless
# KOSMOS_DART_TEST_RPC_PORT is set, so a gnodev already on 26657 is left alone.
set -euo pipefail

package_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
rpc_port="${KOSMOS_DART_TEST_RPC_PORT:-26758}"
rpc_address="127.0.0.1:${rpc_port}"

for required_command in gnodev curl dart; do
  if ! command -v "$required_command" >/dev/null 2>&1; then
    echo "error: '$required_command' not found" >&2
    exit 1
  fi
done

working_directory="$(mktemp -d)"
gnodev_log="${working_directory}/gnodev.log"
gnodev_process_id=""
stop_gnodev_and_clean_up() {
  if [[ -n "$gnodev_process_id" ]]; then
    kill "$gnodev_process_id" 2>/dev/null || true
    wait "$gnodev_process_id" 2>/dev/null || true
  fi
  rm -rf "$working_directory"
}
trap stop_gnodev_and_clean_up EXIT

# gnodev funds the test1 account at genesis, which the tests sign with.
(cd "$working_directory" && exec gnodev local -no-web -no-watch \
  -node-rpc-listener "$rpc_address" \
  -paths gno.land/r/demo/counter \
  >"$gnodev_log" 2>&1) &
gnodev_process_id=$!
is_gnodev_ready=false
for _ in $(seq 1 60); do
  if curl -sf "http://${rpc_address}/status" >/dev/null 2>&1; then
    is_gnodev_ready=true
    break
  fi
  sleep 1
done
if ! $is_gnodev_ready; then
  echo "FAIL: gnodev did not answer on ${rpc_address} within 60 seconds" >&2
  tail -20 "$gnodev_log" >&2 || true
  exit 1
fi

cd "$package_directory"
GNODEV_RPC_URL="http://${rpc_address}" dart test --tags gnodev --run-skipped
