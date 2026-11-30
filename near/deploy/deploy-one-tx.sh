#!/bin/sh
# Deploy, init, and delete the full-access key in one transaction.
# The account must already exist and the signer must be that account.
# A later transaction that only deletes the key is not this deploy.
# Build the wasm with `cargo build --release --target wasm32-unknown-unknown`
# and do not pass `--features sandbox-token`.
set -eu

usage() {
  echo "usage: deploy-one-tx.sh --account ACCOUNT --wasm FILE --public-key ed25519:... --args JSON --network testnet|mainnet [--key-file FILE] [--send]" >&2
  exit 2
}

account=""
wasm=""
public_key=""
args=""
network=""
key_file=""
send=0

while [ $# -gt 0 ]; do
  case "$1" in
    --account) account="$2"; shift 2 ;;
    --wasm) wasm="$2"; shift 2 ;;
    --public-key) public_key="$2"; shift 2 ;;
    --args) args="$2"; shift 2 ;;
    --network) network="$2"; shift 2 ;;
    --key-file) key_file="$2"; shift 2 ;;
    --send) send=1; shift ;;
    *) usage ;;
  esac
done

[ -n "$account" ] && [ -n "$wasm" ] && [ -n "$public_key" ] && [ -n "$args" ] && [ -n "$network" ] || usage
[ -f "$wasm" ] || { echo "wasm file is missing" >&2; exit 2; }
case "$network" in
  testnet) ;;
  mainnet)
    [ "${NEAR_SPEND_GO:-}" = "1" ] || { echo "mainnet deploy needs NEAR_SPEND_GO=1" >&2; exit 2; }
    ;;
  *) echo "network must be testnet or mainnet" >&2; exit 2 ;;
esac
case "$public_key" in
  ed25519:*) ;;
  *) echo "public key must start with ed25519:" >&2; exit 2 ;;
esac

near_bin="${NEAR_BIN:-near}"
set -- \
  "$near_bin" transaction construct-transaction "$account" "$account" \
  add-action deploy-contract use-file "$wasm" with-init-call new json-args "$args" \
  prepaid-gas "100 Tgas" attached-deposit "0 NEAR" \
  add-action delete-key "$public_key" \
  skip network-config "$network"

if [ "$send" -eq 0 ]; then
  printf '%s\n' "$*"
  echo "dry run. pass --send to sign and broadcast this one transaction."
  exit 0
fi

[ -n "$key_file" ] && [ -f "$key_file" ] || { echo "send needs --key-file" >&2; exit 2; }
exec "$@" sign-with-access-key-file "$key_file" send
