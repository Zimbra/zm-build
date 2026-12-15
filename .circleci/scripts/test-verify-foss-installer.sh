#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERIFIER="$SCRIPT_DIR/verify-foss-installer.sh"

if [[ ! -x "$VERIFIER" ]]; then
  chmod +x "$VERIFIER"
fi

if [[ ! -f "$VERIFIER" ]]; then
  echo "ERROR: Verifier script not found: $VERIFIER" >&2
  exit 1
fi

bash -n "$VERIFIER"

if "$VERIFIER" >/dev/null 2>&1; then
  echo "ERROR: Verifier should fail when required arguments are missing." >&2
  exit 1
fi

echo "PASS: FOSS verifier script syntax and required-argument checks passed."
