#!/usr/bin/env bash

set -euo pipefail

BUILD_ROOT="${1:-../BUILDS}"
OUTPUT_DIR="$BUILD_ROOT/verified-u20"
EXPECTED_PACKAGES=(
  zimbra-apache
  zimbra-core
  zimbra-dnscache
  zimbra-imapd
  zimbra-ldap
  zimbra-logger
  zimbra-mta
  zimbra-proxy
  zimbra-snmp
  zimbra-spell
  zimbra-store
)

TARBALLS=()
while IFS= read -r TARBALL; do
  [ -n "$TARBALL" ] && TARBALLS+=("$TARBALL")
done < <(
  find "$BUILD_ROOT" -type f -name 'zcs-*UBUNTU20_64*.tgz' \
    ! -path "$OUTPUT_DIR/*" -print | sort
)

if [ "${#TARBALLS[@]}" -ne 1 ]; then
  echo "ERROR: Expected one Ubuntu 20 ZCS tarball, found ${#TARBALLS[@]}." >&2
  exit 1
fi

TARBALL="${TARBALLS[0]}"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT

tar -tzf "$TARBALL" > "$TEMP_DIR/members.txt"
if grep -Eq '(^/|(^|/)\.\.(/|$))' "$TEMP_DIR/members.txt"; then
  echo "ERROR: Tarball contains an unsafe path." >&2
  exit 1
fi

tar -xzf "$TARBALL" -C "$TEMP_DIR"
INSTALLER="$(find "$TEMP_DIR" -type f -name install.sh -print -quit)"
if [ -z "$INSTALLER" ] || [ ! -x "$INSTALLER" ]; then
  echo "ERROR: Tarball does not contain an executable install.sh." >&2
  exit 1
fi

PACKAGE_FILES=()
for PACKAGE in "${EXPECTED_PACKAGES[@]}"; do
  MATCHES=()
  while IFS= read -r MATCH; do
    [ -n "$MATCH" ] && MATCHES+=("$MATCH")
  done < <(find "$TEMP_DIR" -type f -name "${PACKAGE}_*.deb" -print)
  if [ "${#MATCHES[@]}" -ne 1 ]; then
    echo "ERROR: Expected one ${PACKAGE} .deb in the tarball, found ${#MATCHES[@]}." >&2
    exit 1
  fi
  PACKAGE_FILES+=("${MATCHES[0]}")
done

mkdir -p "$OUTPUT_DIR"
cp "$TARBALL" "${PACKAGE_FILES[@]}" "$OUTPUT_DIR/"
(
  cd "$OUTPUT_DIR"
  sha256sum ./*.tgz ./*.deb > SHA256SUMS
)

echo "PASS: Verified installer and ${#PACKAGE_FILES[@]} Ubuntu 20 packages."
echo "Artifacts staged in: $OUTPUT_DIR"