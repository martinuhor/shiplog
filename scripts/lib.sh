# Shared helpers for deploy.sh and demo.sh. Source this file; do not run it.
#
# Settings read here (environment variables):
#   CHAIN_ID           default onyx-1
#   REMOTE             default https://rpc.onyx.testnets.gno.land:443
#   WEB                gnoweb base URL, used only to print links.
#                      Default https://onyx.testnets.gno.land
#   GNOKEY             gnokey binary. Default: .tools/bin/gnokey if built,
#                      else the one on PATH.
#   GNOKEY_HOME        gnokey keybase directory. Default: gnokey's own default.
#   KEY_PASSWORD_FILE  file holding the key password, for unattended runs.
#                      Without it gnokey asks for the password on each
#                      transaction. Only use this with a throwaway testnet key.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

CHAIN_ID="${CHAIN_ID:-onyx-1}"
REMOTE="${REMOTE:-https://rpc.onyx.testnets.gno.land:443}"
WEB="${WEB:-https://onyx.testnets.gno.land}"
GNOKEY_HOME="${GNOKEY_HOME:-}"
KEY_PASSWORD_FILE="${KEY_PASSWORD_FILE:-}"

die() {
	echo "$(basename "$0"): $*" >&2
	exit 1
}

if [ -z "${GNOKEY:-}" ]; then
	if [ -x "$ROOT/.tools/bin/gnokey" ]; then
		GNOKEY="$ROOT/.tools/bin/gnokey"
	else
		GNOKEY="gnokey"
	fi
fi
command -v "$GNOKEY" >/dev/null 2>&1 || die "gnokey not found. Run 'make tools' or set GNOKEY."

HOME_ARGS=()
if [ -n "$GNOKEY_HOME" ]; then
	HOME_ARGS=(-home "$GNOKEY_HOME")
fi
if [ -n "$KEY_PASSWORD_FILE" ] && [ ! -r "$KEY_PASSWORD_FILE" ]; then
	die "cannot read KEY_PASSWORD_FILE ($KEY_PASSWORD_FILE)"
fi

# key_address prints the address of a key in the keybase, or nothing.
key_address() {
	"$GNOKEY" list ${HOME_ARGS[@]+"${HOME_ARGS[@]}"} |
		awk -v name="$1" '$2 == name && $3 == "(local)" { for (i = 4; i < NF; i++) if ($i == "addr:") { print $(i + 1); exit } }'
}

# require_key checks that a key exists and prints its address.
require_key() {
	local addr
	[ -n "$1" ] || die "set $2 to the name of a gnokey key (see '$GNOKEY list')"
	addr="$(key_address "$1")"
	[ -n "$addr" ] || die "key '$1' not found in the gnokey keybase"
	echo "$addr"
}

# check_namespace rejects anything that is not a plain namespace name.
check_namespace() {
	case "$1" in
	*[!a-z0-9_]* | "") die "NAMESPACE must contain only a-z, 0-9 and _" ;;
	esac
}

# send_tx runs `gnokey maketx <kind> <flags...> <key>`, signing with the key
# given as the first argument, and broadcasts the result.
send_tx() {
	local key="$1" kind="$2"
	shift 2
	local args=("$kind" "$@" -broadcast -chainid "$CHAIN_ID" -remote "$REMOTE" ${HOME_ARGS[@]+"${HOME_ARGS[@]}"})

	if [ -n "$KEY_PASSWORD_FILE" ]; then
		"$GNOKEY" maketx "${args[@]}" -insecure-password-stdin -quiet "$key" <"$KEY_PASSWORD_FILE"
	else
		"$GNOKEY" maketx "${args[@]}" "$key"
	fi
}

# query runs a read-only ABCI query, e.g. `query vm/qeval 'path.Func()'`.
query() {
	"$GNOKEY" query "$1" -data "$2" -remote "$REMOTE"
}
