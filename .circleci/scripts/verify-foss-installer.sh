#!/usr/bin/env bash
set -euo pipefail

TARBALL="${1:?Installer tarball is required}"
RELEASE_NO="${2:?Release version is required}"
RELEASE_CANDIDATE="${3:?Release candidate is required}"
BUILD_NO="${4:?Build number is required}"
BUILD_OS="${5:?Build OS is required}"

[[ -s "$TARBALL" ]] || { echo "ERROR: Installer tarball is missing or empty." >&2; exit 1; }
ROOT="$(basename "$TARBALL" .tgz)"
case "$ROOT" in
  "zcs-${RELEASE_NO}_${RELEASE_CANDIDATE}_${BUILD_NO}.${BUILD_OS}."*) ;;
  *) echo "ERROR: Installer filename does not match the requested build." >&2; exit 1 ;;
esac

check_metadata() {
  local name="$1" expected="$2" actual
  actual="$(tar -xOzf "$TARBALL" "$ROOT/$name")"
  if [[ "$actual" != "$expected" ]]; then
    echo "ERROR: $name does not match the requested build." >&2
    exit 1
  fi
}

check_metadata .BUILD_TYPE FOSS
check_metadata .BUILD_RELEASE_NO "$RELEASE_NO"
check_metadata .BUILD_RELEASE_CANDIDATE "$RELEASE_CANDIDATE"
check_metadata .BUILD_NUM "$BUILD_NO"
check_metadata .BUILD_PLATFORM "$BUILD_OS"

if [[ "$BUILD_OS" != "UBUNTU22_64" ]]; then
  echo "ERROR: This validation currently supports UBUNTU22_64 only." >&2
  exit 1
fi

TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT
tar -tzf "$TARBALL" > "$TEMP_DIR/listing"
EXPECTED_VERSION="${RELEASE_NO}.${RELEASE_CANDIDATE}.${BUILD_NO}.${BUILD_OS/_/.}"

for PACKAGE in apache core dnscache imapd ldap logger mta proxy snmp spell store; do
  PACKAGE_NAME="zimbra-$PACKAGE"
  MEMBER="$ROOT/packages/${PACKAGE_NAME}_${EXPECTED_VERSION}_amd64.deb"
  if [[ "$(grep -Fxc "$MEMBER" "$TEMP_DIR/listing" || true)" != "1" ]]; then
    echo "ERROR: Expected exactly one matching $PACKAGE_NAME package in installer." >&2
    exit 1
  fi
  tar -xOzf "$TARBALL" "$MEMBER" > "$TEMP_DIR/package.deb"
  if [[ ! -s "$TEMP_DIR/package.deb" ]] ||
     [[ "$(dpkg-deb -f "$TEMP_DIR/package.deb" Package)" != "$PACKAGE_NAME" ]] ||
     [[ "$(dpkg-deb -f "$TEMP_DIR/package.deb" Version)" != "$EXPECTED_VERSION" ]] ||
     [[ "$(dpkg-deb -f "$TEMP_DIR/package.deb" Architecture)" != "amd64" ]]; then
    echo "ERROR: Invalid package metadata for $PACKAGE_NAME." >&2
    exit 1
  fi
done

echo "PASS: FOSS installer metadata and package versions verified."