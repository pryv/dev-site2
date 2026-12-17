#!/usr/bin/env bash
# Refuses a build of the site that documents a feature merged on main but not yet in a core release.
# Today: the account transfer of the auto-deletion (its pages name the beneficiary). Publish from a branch
# that reverts those docs (git revert -m 1 00a4967), or set TRANSFER_DOCS_RELEASED=1 once a core release carries
# the transfer.
set -euo pipefail
dir="${1:-dist}"
if [ "${TRANSFER_DOCS_RELEASED:-}" = "1" ]; then
  echo "[gate:unreleased] TRANSFER_DOCS_RELEASED=1: account transfer docs allowed"
  exit 0
fi
hits=$(grep -rlis 'beneficiary' "$dir" || true)
if [ -n "$hits" ]; then
  echo "[gate:unreleased] REFUSED: the build documents the account transfer, which no core release carries yet." >&2
  echo "Publish from a branch reverting its docs (git revert -m 1 00a4967), or set TRANSFER_DOCS_RELEASED=1 at its release." >&2
  echo "$hits" | head -10 >&2
  exit 1
fi
echo "[gate:unreleased] OK: no unreleased account transfer docs in $dir"
