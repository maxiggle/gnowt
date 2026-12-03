#!/usr/bin/env bash
# Deploys the vault realm to a fresh local gnodev chain and calls it the way
# the wallet does: open, deposit, withdraw within and above the daily limit,
# then a guardian-approved withdrawal. Fails on the first unexpected result.
#
# Usage: contracts/vault/integration/deploy_and_call.sh
# Requires gnodev, gnokey and curl. Uses port 26757 unless
# VAULT_TEST_RPC_PORT is set, so a gnodev already on 26657 is left alone.
set -euo pipefail

vault_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
package_path="gno.land/r/gnowt/vault/v1"
rpc_port="${VAULT_TEST_RPC_PORT:-26757}"
rpc_address="127.0.0.1:${rpc_port}"
chain_id="dev"
# Only protects the throwaway keybase below, which is deleted on exit.
keybase_password="vault-integration"
gas_arguments=(-gas-fee 1000000ugnot -gas-wanted 50000000)

for required_command in gnodev gnokey curl; do
  if ! command -v "$required_command" >/dev/null 2>&1; then
    echo "error: '$required_command' not found" >&2
    exit 1
  fi
done

working_directory="$(mktemp -d)"
keybase_home="${working_directory}/gnokey-home"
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

fail() {
  echo "FAIL: $*" >&2
  echo "--- last gnodev output ---" >&2
  tail -20 "$gnodev_log" >&2 || true
  exit 1
}

# Fresh random keys, so no mnemonic lives in the repo; gnokey prints the
# mnemonic, which is discarded.
create_key() {
  local key_name="$1"
  printf '%s\n%s\n' "$keybase_password" "$keybase_password" |
    gnokey add -home "$keybase_home" -insecure-password-stdin -quiet \
      "$key_name" >/dev/null 2>&1
}

# gnokey list prints "0. owner (local) - addr: g1... pub: gpub1..., path: <nil>".
address_of_key() {
  local key_name="$1"
  gnokey list -home "$keybase_home" |
    sed -n "s/.* ${key_name} (local) - addr: \([^ ]*\) .*/\1/p"
}

# gnodev loads realms given on its command line before it loads
# gno.land/p/nt/avl/v0, so the vault is deployed with addpkg once it runs.
start_gnodev() {
  (cd "$working_directory" && exec gnodev local -no-web -no-watch \
    -node-rpc-listener "$rpc_address" \
    -paths gno.land/p/nt/avl/v0 \
    -add-account "${owner_address}=100000000000ugnot" \
    -add-account "${guardian_address}=100000000000ugnot" \
    >"$gnodev_log" 2>&1) &
  gnodev_process_id=$!
  for _ in $(seq 1 60); do
    if curl -sf "http://${rpc_address}/status" >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
  done
  fail "gnodev did not answer on ${rpc_address} within 60 seconds"
}

# Usage: run_as <key name> <gnokey maketx subcommand and arguments...>
run_as() {
  local key_name="$1"
  shift
  echo "$keybase_password" |
    gnokey maketx "$@" "${gas_arguments[@]}" -broadcast -chainid "$chain_id" \
      -remote "$rpc_address" -home "$keybase_home" -insecure-password-stdin \
      "$key_name" 2>&1
}

# Usage: call_vault_as <key name> <function> [gnokey call arguments...]
call_vault_as() {
  local key_name="$1" function_name="$2"
  shift 2
  run_as "$key_name" call -pkgpath "$package_path" -func "$function_name" "$@"
}

# Prints what a read-only vault expression evaluates to, such as (1000 int64).
evaluate() {
  local expression="$1"
  gnokey query vm/qeval -data "${package_path}.${expression}" \
    -remote "$rpc_address" 2>&1 | sed -n 's/^data: //p'
}

ugnot_balance_of() {
  local address="$1"
  gnokey query "bank/balances/${address}" -remote "$rpc_address" 2>&1 |
    sed -n 's/^data: "\([0-9]*\)ugnot"$/\1/p'
}

expect_equal() {
  local description="$1" expected="$2" actual="$3"
  [[ "$expected" == "$actual" ]] ||
    fail "${description}: expected '${expected}', got '${actual}'"
  echo "ok: ${description}"
}

expect_success() {
  local description="$1" output="$2"
  grep -q '^OK!' <<<"$output" || fail "${description}: ${output}"
  echo "ok: ${description}"
}

expect_abort() {
  local description="$1" expected_message="$2" output="$3"
  grep -qF "$expected_message" <<<"$output" ||
    fail "${description}: expected an abort with '${expected_message}', got: ${output}"
  echo "ok: ${description}"
}

create_key owner
create_key guardian
create_key recipient
owner_address="$(address_of_key owner)"
guardian_address="$(address_of_key guardian)"
recipient_address="$(address_of_key recipient)"

start_gnodev

# Tests stay off-chain, as they would on onyx-1.
deploy_directory="${working_directory}/vault"
mkdir -p "$deploy_directory"
cp "$vault_directory"/gnomod.toml "$deploy_directory"/
find "$vault_directory" -maxdepth 1 -name '*.gno' ! -name '*_test.gno' \
  -exec cp {} "$deploy_directory"/ \;

expect_success "deploy ${package_path}" \
  "$(run_as owner addpkg -pkgdir "$deploy_directory" -pkgpath "$package_path")"

expect_success "owner opens a vault with a 100 ugnot daily limit" \
  "$(call_vault_as owner OpenVault -args "$guardian_address" -args 100)"
expect_success "owner deposits 1000 ugnot" \
  "$(call_vault_as owner Deposit -send 1000ugnot)"
expect_equal "balance after the deposit" "(1000 int64)" \
  "$(evaluate "BalanceInUgnot(\"${owner_address}\")")"

expect_success "owner withdraws 60 ugnot within the limit" \
  "$(call_vault_as owner Withdraw -args "$recipient_address" -args 60)"
expect_equal "recipient holds the 60 ugnot" "60" \
  "$(ugnot_balance_of "$recipient_address")"
expect_equal "limit left after the withdrawal" "(40 int64)" \
  "$(evaluate "RemainingDailyLimitInUgnot(\"${owner_address}\")")"
expect_abort "a withdrawal above the limit aborts" \
  "vault: amount is above what the daily limit allows" \
  "$(call_vault_as owner Withdraw -args "$recipient_address" -args 41 || true)"

expect_success "owner requests a 500 ugnot withdrawal" \
  "$(call_vault_as owner RequestWithdrawal -args "$recipient_address" -args 500)"
expect_abort "the owner cannot approve their own request" \
  "vault: only the vault's guardian can approve" \
  "$(call_vault_as owner ApproveWithdrawal -args "$owner_address" -args 1 || true)"
expect_success "guardian approves the request" \
  "$(call_vault_as guardian ApproveWithdrawal -args "$owner_address" -args 1)"
expect_equal "recipient holds both withdrawals" "560" \
  "$(ugnot_balance_of "$recipient_address")"
expect_equal "balance after both withdrawals" "(440 int64)" \
  "$(evaluate "BalanceInUgnot(\"${owner_address}\")")"

render_output="$(gnokey query vm/qrender -data "${package_path}:${owner_address}" \
  -remote "$rpc_address" 2>&1)"
expect_abort "gnoweb shows the vault's balance" "| Balance | 440 ugnot |" \
  "$render_output"

echo "vault integration test passed"
