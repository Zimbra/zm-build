#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT

ROOT="zcs-10.1.0_GA_123.UBUNTU22_64.20261214000000"
VERSION="10.1.0.GA.123.UBUNTU22.64"
PACKAGES="$TEMP_DIR/$ROOT/packages"
ARCHIVE="$TEMP_DIR/$ROOT.tgz"
mkdir -p "$PACKAGES" "$TEMP_DIR/bin"

printf '%s\n' FOSS > "$TEMP_DIR/$ROOT/.BUILD_TYPE"
printf '%s\n' 10.1.0 > "$TEMP_DIR/$ROOT/.BUILD_RELEASE_NO"
printf '%s\n' GA > "$TEMP_DIR/$ROOT/.BUILD_RELEASE_CANDIDATE"
printf '%s\n' 123 > "$TEMP_DIR/$ROOT/.BUILD_NUM"
printf '%s\n' UBUNTU22_64 > "$TEMP_DIR/$ROOT/.BUILD_PLATFORM"

for PACKAGE in apache core dnscache imapd ldap logger mta proxy snmp spell store; do
  printf 'zimbra-%s|%s|amd64\n' "$PACKAGE" "$VERSION" > "$PACKAGES/zimbra-${PACKAGE}_${VERSION}_amd64.deb"
done

printf '%s\n' \
  '#!/usr/bin/env bash' \
  'case "$3" in' \
  "  Package) cut -d '|' -f 1 \"\$2\" ;;" \
  "  Version) cut -d '|' -f 2 \"\$2\" ;;" \
  "  Architecture) cut -d '|' -f 3 \"\$2\" ;;" \
  'esac' > "$TEMP_DIR/bin/dpkg-deb"
chmod +x "$TEMP_DIR/bin/dpkg-deb"
export PATH="$TEMP_DIR/bin:$PATH"

make_archive() {
  tar -czf "$ARCHIVE" -C "$TEMP_DIR" "$ROOT"
}

verify() {
  bash "$REPO_ROOT/.circleci/scripts/verify-foss-installer.sh" "$ARCHIVE" 10.1.0 GA "$1" UBUNTU22_64
}

make_archive
verify 123
if verify 124; then
  echo 'ERROR: Wrong build was accepted.' >&2
  exit 1
fi

printf 'zimbra-store|wrong|amd64\n' > "$PACKAGES/zimbra-store_${VERSION}_amd64.deb"
make_archive
if verify 123; then
  echo 'ERROR: Wrong package version was accepted.' >&2
  exit 1
fi

rm "$PACKAGES/zimbra-store_${VERSION}_amd64.deb"
make_archive
if verify 123; then
  echo 'ERROR: Missing package was accepted.' >&2
  exit 1
fi

echo 'PASS: FOSS installer verification tests.'