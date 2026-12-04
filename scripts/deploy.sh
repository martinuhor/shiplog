#!/usr/bin/env bash
#
# Deploys the ShipLog realm, and optionally the shipdemo example realm, with
# `gnokey maketx addpkg`.
#
# The sources in realms/ use the placeholder namespace gno.land/r/shiplog.
# This script copies them to build/, rewrites the namespace to the one you
# deploy under, and uploads the copy. Test files are left out: they are not
# needed on chain and every stored byte costs a storage deposit.
#
# Usage:
#   KEY=<gnokey key name> scripts/deploy.sh                   # ShipLog on onyx-1
#   KEY=<key> PACKAGES="shiplog shipdemo" scripts/deploy.sh   # both realms
#   KEY=<key> PACKAGES=shipdemo scripts/deploy.sh             # only the example
#   KEY=<key> DRY_RUN=1 scripts/deploy.sh                     # simulate only
#   KEY=<key> CHAIN_ID=dev REMOTE=127.0.0.1:26657 scripts/deploy.sh   # gnodev
#
# Settings (environment variables), in addition to those in scripts/lib.sh:
#   KEY          gnokey key name that signs and pays. Required.
#   NAMESPACE    namespace to deploy under. Default: the address of KEY, which
#                every account may deploy to without registering a name.
#   PACKAGES     realms to deploy, in order. Default "shiplog". shipdemo
#                imports ShipLog from the same namespace, so deploy ShipLog
#                there first. A package path can only be deployed once.
#   DRY_RUN      1 to simulate the transactions without broadcasting them
#   GAS_WANTED   gas limit per transaction, default 100000000
#   GAS_FEE      fee per transaction, default 200000ugnot (0.2 GNOT)
#   MAX_DEPOSIT  cap on the storage deposit per transaction,
#                default 20000000ugnot (20 GNOT)

set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

KEY="${KEY:-}"
NAMESPACE="${NAMESPACE:-}"
PACKAGES="${PACKAGES:-shiplog}"
DRY_RUN="${DRY_RUN:-0}"
GAS_WANTED="${GAS_WANTED:-100000000}"
GAS_FEE="${GAS_FEE:-200000ugnot}"
MAX_DEPOSIT="${MAX_DEPOSIT:-20000000ugnot}"

PLACEHOLDER="gno.land/r/shiplog"

ADDRESS="$(require_key "$KEY" KEY)"
[ -n "$NAMESPACE" ] || NAMESPACE="$ADDRESS"
check_namespace "$NAMESPACE"
for pkg in $PACKAGES; do
	case "$pkg" in
	shiplog | shipdemo) ;;
	*) die "unknown package '$pkg' in PACKAGES (use shiplog, shipdemo)" ;;
	esac
done

TARGET="gno.land/r/$NAMESPACE"

# build_pkg copies realms/<name> to build/<name> without tests and points it
# at the target namespace.
build_pkg() {
	local name="$1"
	local src="$ROOT/realms/$name"
	local out="$ROOT/build/$name"
	local f

	[ -d "$src" ] || die "missing $src"
	rm -rf "$out"
	mkdir -p "$out"
	for f in "$src"/*.gno "$src"/gnomod.toml; do
		case "$f" in
		*_test.gno) continue ;;
		esac
		sed "s|$PLACEHOLDER/|$TARGET/|g" "$f" >"$out/$(basename "$f")"
	done
	grep -q "^module = \"$TARGET/$name\"$" "$out/gnomod.toml" ||
		die "could not set the module path in $out/gnomod.toml"
}

# add_pkg uploads build/<name> as gno.land/r/<namespace>/<name>.
add_pkg() {
	local name="$1"
	local simulate="test"

	if [ "$DRY_RUN" = "1" ]; then
		simulate="only"
	fi
	echo
	echo "==> addpkg $TARGET/$name"
	send_tx "$KEY" addpkg \
		-pkgpath "$TARGET/$name" \
		-pkgdir "$ROOT/build/$name" \
		-gas-wanted "$GAS_WANTED" \
		-gas-fee "$GAS_FEE" \
		-max-deposit "$MAX_DEPOSIT" \
		-simulate "$simulate"
}

echo "key:       $KEY ($ADDRESS)"
echo "chain:     $CHAIN_ID at $REMOTE"
echo "namespace: $TARGET"
if [ "$DRY_RUN" = "1" ]; then
	echo "mode:      dry run, nothing is broadcast"
fi

for pkg in $PACKAGES; do
	build_pkg "$pkg"
	add_pkg "$pkg"
done

echo
if [ "$DRY_RUN" = "1" ]; then
	echo "Dry run finished. Nothing was deployed."
	exit 0
fi
echo "Deployed. A new package can take a few seconds to show up."
for pkg in $PACKAGES; do
	echo "  $WEB/r/$NAMESPACE/$pkg"
done
echo
echo "Next: KEY=$KEY NAMESPACE=$NAMESPACE REPO_URL=<your public repo> scripts/demo.sh"
