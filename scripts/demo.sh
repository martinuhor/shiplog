#!/usr/bin/env bash
#
# Runs the ShipLog loop against a deployed realm with real transactions:
#
#   1. RegisterProject   (KEY)
#   2. AddMilestone      (KEY)
#   3. AddReview         (REVIEWER_KEY, or KEY if there is none)
#   4. Endorse           (REVIEWER_KEY only: owners cannot endorse themselves)
#
# and then prints the project page as the realm renders it.
#
# Usage:
#   KEY=<key> REPO_URL=https://github.com/you/shiplog scripts/demo.sh
#   KEY=<key> REVIEWER_KEY=<second key> REPO_URL=... scripts/demo.sh
#
# Running it again with the same PROJECT_NAME reuses the project and adds
# another milestone and review to it.
#
# Settings (environment variables), in addition to those in scripts/lib.sh:
#   KEY              gnokey key name of the project owner. Required.
#   REVIEWER_KEY     a second key that reviews and endorses. Optional.
#   NAMESPACE        namespace ShipLog was deployed under.
#                    Default: the address of KEY.
#   REPO_URL         the project's public repository. Required when the
#                    project is not registered yet.
#   PROJECT_NAME     default "ShipLog"
#   PROJECT_SUMMARY  default: a one-line description of ShipLog
#   DEMO_URL         default: the gnoweb page of the deployed realm
#   MILESTONE_TITLE, MILESTONE_SUMMARY, MILESTONE_LINK
#   REVIEW_TAG       EDGE_CASE, UX or COMPOSABILITY. Default COMPOSABILITY
#   REVIEW_COMMENT, ENDORSE_COMMENT
#   GAS_WANTED       gas limit per transaction, default 30000000
#   GAS_FEE          fee per transaction, default 50000ugnot (0.05 GNOT)
#   MAX_DEPOSIT      cap on the storage deposit per transaction,
#                    default 2000000ugnot (2 GNOT)

set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

KEY="${KEY:-}"
REVIEWER_KEY="${REVIEWER_KEY:-}"
NAMESPACE="${NAMESPACE:-}"
GAS_WANTED="${GAS_WANTED:-30000000}"
GAS_FEE="${GAS_FEE:-50000ugnot}"
MAX_DEPOSIT="${MAX_DEPOSIT:-2000000ugnot}"

OWNER="$(require_key "$KEY" KEY)"
[ -n "$NAMESPACE" ] || NAMESPACE="$OWNER"
check_namespace "$NAMESPACE"
REVIEWER=""
if [ -n "$REVIEWER_KEY" ] && [ "$REVIEWER_KEY" != "$KEY" ]; then
	REVIEWER="$(require_key "$REVIEWER_KEY" REVIEWER_KEY)"
fi

PKGPATH="gno.land/r/$NAMESPACE/shiplog"
PAGE="$WEB/r/$NAMESPACE/shiplog"

PROJECT_NAME="${PROJECT_NAME:-ShipLog}"
PROJECT_SUMMARY="${PROJECT_SUMMARY:-Ship in public: on-chain milestones with tagged peer reviews and endorsements}"
REPO_URL="${REPO_URL:-}"
DEMO_URL="${DEMO_URL:-$PAGE}"
MILESTONE_TITLE="${MILESTONE_TITLE:-Realm live on $CHAIN_ID}"
MILESTONE_SUMMARY="${MILESTONE_SUMMARY:-RegisterProject, AddMilestone, AddReview and Render work end to end with real transactions}"
MILESTONE_LINK="${MILESTONE_LINK:-$PAGE}"
REVIEW_TAG="${REVIEW_TAG:-COMPOSABILITY}"
REVIEW_COMMENT="${REVIEW_COMMENT:-GetProject and EndorsementCount return plain values, so another realm can read a project without knowing how ShipLog stores it.}"
ENDORSE_COMMENT="${ENDORSE_COMMENT:-Followed the README from a clean checkout and the whole loop worked.}"

# The name goes into a query expression below, so hold it to the characters
# the realm accepts.
case "$PROJECT_NAME" in
*[!A-Za-z0-9\ ._-]* | "") die "PROJECT_NAME may contain only letters, digits, spaces, '.', '_' and '-'" ;;
esac

# call runs one realm function as a transaction, prints the result and stores
# the first returned uint64 in RESULT_ID.
call() {
	local key="$1" fn="$2" out
	shift 2
	local args=()
	local a
	for a in "$@"; do
		args+=(-args "$a")
	done

	echo
	echo "==> $fn ($key)"
	out="$(send_tx "$key" call -pkgpath "$PKGPATH" -func "$fn" "${args[@]}" \
		-gas-wanted "$GAS_WANTED" -gas-fee "$GAS_FEE" -max-deposit "$MAX_DEPOSIT")" || {
		echo "$out"
		die "$fn failed"
	}
	echo "$out"
	RESULT_ID="$(echo "$out" | sed -n -E 's/^\(([0-9]+) uint64\)$/\1/p' | head -n 1)"
}

echo "realm:    $PKGPATH on $CHAIN_ID"
echo "owner:    $KEY ($OWNER)"
if [ -n "$REVIEWER" ]; then
	echo "reviewer: $REVIEWER_KEY ($REVIEWER)"
else
	echo "reviewer: none, so the owner posts the review and the endorsement is skipped"
fi

query vm/qeval "$PKGPATH.ProjectCount()" >/dev/null 2>&1 ||
	die "cannot read $PKGPATH at $REMOTE. Deploy it first with scripts/deploy.sh."

# 1. Register the project, unless a project with this name already exists.
existing="$(query vm/qeval "$PKGPATH.ProjectIDByName(\"$PROJECT_NAME\")")"
PROJECT_ID="$(echo "$existing" | sed -n -E 's/^(data: )?\(([0-9]+) uint64\)$/\2/p' | head -n 1)"
if [ -n "$PROJECT_ID" ] && [ "$PROJECT_ID" != "0" ]; then
	echo
	echo "==> project \"$PROJECT_NAME\" is already registered as #$PROJECT_ID, reusing it"
else
	[ -n "$REPO_URL" ] || die "set REPO_URL to the project's public repository"
	call "$KEY" RegisterProject "$PROJECT_NAME" "$PROJECT_SUMMARY" "$REPO_URL" "$DEMO_URL"
	PROJECT_ID="$RESULT_ID"
	[ -n "$PROJECT_ID" ] || die "could not read the project ID from the transaction result"
fi

# 2. Ship a milestone.
call "$KEY" AddMilestone "$PROJECT_ID" "$MILESTONE_TITLE" "$MILESTONE_SUMMARY" "$MILESTONE_LINK"
MILESTONE_ID="$RESULT_ID"
[ -n "$MILESTONE_ID" ] || die "could not read the milestone ID from the transaction result"

# 3. Review the milestone.
call "${REVIEWER_KEY:-$KEY}" AddReview "$PROJECT_ID" "$MILESTONE_ID" "$REVIEW_TAG" "$REVIEW_COMMENT"

# 4. Endorse the milestone. One endorsement per address and target.
if [ -n "$REVIEWER" ]; then
	endorsed="$(query vm/qeval "$PKGPATH.HasEndorsed($PROJECT_ID, $MILESTONE_ID, \"$REVIEWER\")")"
	case "$endorsed" in
	*"(true bool)"*) echo && echo "==> $REVIEWER_KEY has already endorsed milestone #$MILESTONE_ID" ;;
	*) call "$REVIEWER_KEY" Endorse "$PROJECT_ID" "$MILESTONE_ID" "$ENDORSE_COMMENT" ;;
	esac
fi

echo
echo "==> Render(\"project/$PROJECT_ID\")"
query vm/qrender "$PKGPATH:project/$PROJECT_ID"

echo
echo "Done. See it on gnoweb:"
echo "  $PAGE"
echo "  $PAGE:project/$PROJECT_ID"
