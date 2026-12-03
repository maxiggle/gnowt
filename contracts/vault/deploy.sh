#!/usr/bin/env bash
# Deploys the vault realm under the signing key's own address namespace,
# gno.land/r/<address>/vault/v1. onyx-1 only lets an address deploy there
# or under a name registered to it, and names are granted by governance.
# gnokey asks for the key's password; nothing here reads or stores it.
#
# Usage: contracts/vault/deploy.sh <gnokey key name>
# Deploys to onyx-1 unless GNO_REMOTE and GNO_CHAIN_ID name another chain.
# GNOKEY_HOME selects a keybase other than gnokey's default.
set -euo pipefail

key_name="${1:?usage: contracts/vault/deploy.sh <gnokey key name>}"
remote="${GNO_REMOTE:-https://rpc.onyx.testnets.gno.land:443}"
chain_id="${GNO_CHAIN_ID:-onyx-1}"
# macOS bash 3.2 treats an empty array as unset under set -u, so the
# arguments are expanded with ${array[@]+...} below.
keybase_arguments=()
[[ -n "${GNOKEY_HOME:-}" ]] && keybase_arguments=(-home "$GNOKEY_HOME")
# Measured: deploying v1 used about 24M gas and locked about 4.0 GNOT of
# storage deposit. Gas costs 1 ugnot per 1000 on onyx-1.
gas_wanted=50000000
gas_fee_in_ugnot=50000
max_storage_deposit_in_ugnot=6000000
seconds_to_wait_for_enabling=120

vault_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

for required_command in gnokey curl; do
  if ! command -v "$required_command" >/dev/null 2>&1; then
    echo "error: '$required_command' not found" >&2
    exit 1
  fi
done

# gnokey list prints "0. name (local) - addr: g1... pub: gpub1..., path: <nil>".
deployer_address="$(gnokey list ${keybase_arguments[@]+"${keybase_arguments[@]}"} |
  sed -n "s/^[0-9]*\. ${key_name} ([a-z]*) - addr: \([^ ]*\) .*/\1/p")"
if [[ -z "$deployer_address" ]]; then
  echo "error: no key named '${key_name}' in gnokey list" >&2
  exit 1
fi

# gnomod.toml names the realm gno.land/r/gnowt/vault/v1 for local work; the
# chain replaces the module path with the one it is deployed to.
module_path="$(sed -n 's/^module = "\(.*\)"$/\1/p' "$vault_directory/gnomod.toml")"
realm_subpath="${module_path#gno.land/r/*/}"
package_path="gno.land/r/${deployer_address}/${realm_subpath}"

query() {
  gnokey query "$@" -remote "$remote" 2>&1
}

echo "Deploying ${package_path}"
echo "  chain:   ${chain_id} (${remote})"
echo "  balance: $(query "bank/balances/${deployer_address}" | sed -n 's/^data: //p')"
echo "  costs up to $((gas_fee_in_ugnot + max_storage_deposit_in_ugnot)) ugnot"

# Deployed code is immutable: a change ships as a new version path.
if query vm/qfile -data "$package_path" | grep -q 'gnomod.toml'; then
  echo "error: ${package_path} already exists; bump the version in gnomod.toml" >&2
  exit 1
fi

working_directory="$(mktemp -d)"
trap 'rm -rf "$working_directory"' EXIT
deploy_directory="${working_directory}/vault"
mkdir -p "$deploy_directory"
cp "$vault_directory/gnomod.toml" "$deploy_directory/"
# Tests stay off-chain: they cost storage deposit and serve no caller.
find "$vault_directory" -maxdepth 1 -name '*.gno' ! -name '*_test.gno' \
  -exec cp {} "$deploy_directory/" \;

gnokey maketx addpkg ${keybase_arguments[@]+"${keybase_arguments[@]}"} \
  -pkgpath "$package_path" -pkgdir "$deploy_directory" \
  -gas-wanted "$gas_wanted" -gas-fee "${gas_fee_in_ugnot}ugnot" \
  -max-deposit "${max_storage_deposit_in_ugnot}ugnot" \
  -broadcast -chainid "$chain_id" -remote "$remote" \
  "$key_name"

# onyx-1 enables a deployed package only once its checks pass.
echo "Waiting for ${package_path} to be enabled..."
for _ in $(seq 1 "$seconds_to_wait_for_enabling"); do
  if query vm/qrender -data "${package_path}:" | grep -q '# Vault'; then
    echo "Enabled: https://onyx.testnets.gno.land/r/${deployer_address}/${realm_subpath}"
    exit 0
  fi
  sleep 1
done
echo "error: not enabled after ${seconds_to_wait_for_enabling} seconds." >&2
echo "Look up ${package_path} at https://gpas.onyx.testnets.gno.land" >&2
exit 1
