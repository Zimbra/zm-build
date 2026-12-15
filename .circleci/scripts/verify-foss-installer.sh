#!/usr/bin/env bash
set -euo pipefail

TARBALL="${1:?Installer tarball is required}"
RELEASE_NO="${2:?Release version is required}"
RELEASE_CANDIDATE="${3:?Release candidate is required}"
BUILD_NO="${4:?Build number is required}"
BUILD_OS="${5:?Build OS is required}"
PACKAGE_TYPE="${6:?Package type must be deb or rpm}"

[[ -s "$TARBALL" ]] || {
  echo "ERROR: Installer tarball is missing or empty." >&2
  exit 1
}

case "$BUILD_OS" in
  RHEL8_64|RHEL9_64|UBUNTU20_64|UBUNTU22_64|UBUNTU24_64) ;;
  *)
    echo "ERROR: Unsupported build OS: $BUILD_OS" >&2
    exit 1
    ;;
esac

case "$BUILD_OS:$PACKAGE_TYPE" in
  UBUNTU20_64:deb|UBUNTU22_64:deb|UBUNTU24_64:deb|RHEL8_64:rpm|RHEL9_64:rpm) ;;
  *)
    echo "ERROR: Package type $PACKAGE_TYPE does not match $BUILD_OS." >&2
    exit 1
    ;;
esac

ROOT="$(basename "$TARBALL" .tgz)"
case "$ROOT" in
  "zcs-${RELEASE_NO}_${RELEASE_CANDIDATE}_${BUILD_NO}.${BUILD_OS}."*) ;;
  *)
    echo "ERROR: Installer filename does not match the requested build." >&2
    exit 1
    ;;
esac

TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT

check_metadata() {
  local name="$1"
  local expected="$2"
  local actual

  actual="$(tar -xOzf "$TARBALL" "$ROOT/$name")"
  if [[ "$actual" != "$expected" ]]; then
    echo "ERROR: $name does not match the requested build." >&2
    echo "Expected: $expected" >&2
    echo "Actual:   $actual" >&2
    exit 1
  fi
}

check_metadata .BUILD_TYPE FOSS
check_metadata .BUILD_RELEASE_NO "$RELEASE_NO"
check_metadata .BUILD_RELEASE_CANDIDATE "$RELEASE_CANDIDATE"
check_metadata .BUILD_NUM "$BUILD_NO"
check_metadata .BUILD_PLATFORM "$BUILD_OS"

tar -tzf "$TARBALL" > "$TEMP_DIR/listing"

PACKAGES=(
  apache
  core
  dnscache
  imapd
  ldap
  logger
  mta
  proxy
  snmp
  spell
  store
)

for PACKAGE in "${PACKAGES[@]}"; do
  PACKAGE_NAME="zimbra-$PACKAGE"

  case "$PACKAGE_TYPE" in
    deb)
      EXPECTED_VERSION="${RELEASE_NO}.${RELEASE_CANDIDATE}.${BUILD_NO}.${BUILD_OS/_/.}"
      MEMBER="$ROOT/packages/${PACKAGE_NAME}_${EXPECTED_VERSION}_amd64.deb"

      if [[ "$(grep -Fxc "$MEMBER" "$TEMP_DIR/listing" || true)" != "1" ]]; then
        echo "ERROR: Expected exactly one $PACKAGE_NAME package at $MEMBER." >&2
        exit 1
      fi

      tar -xOzf "$TARBALL" "$MEMBER" > "$TEMP_DIR/package.deb"

      [[ -s "$TEMP_DIR/package.deb" ]] || {
        echo "ERROR: Empty package: $PACKAGE_NAME" >&2
        exit 1
      }

      ACTUAL_NAME="$(dpkg-deb -f "$TEMP_DIR/package.deb" Package)"
      ACTUAL_VERSION="$(dpkg-deb -f "$TEMP_DIR/package.deb" Version)"
      ACTUAL_ARCH="$(dpkg-deb -f "$TEMP_DIR/package.deb" Architecture)"

      if [[ "$ACTUAL_NAME" != "$PACKAGE_NAME" ||
            "$ACTUAL_VERSION" != "$EXPECTED_VERSION" ||
            "$ACTUAL_ARCH" != "amd64" ]]; then
        echo "ERROR: Invalid Debian package metadata for $PACKAGE_NAME." >&2
        exit 1
      fi
      ;;

    rpm)
      mapfile -t MEMBERS < <(
        awk -v root="$ROOT/packages/" -v name="$PACKAGE_NAME" \
          'index($0, root) == 1 && $0 ~ /\.rpm$/ && $0 ~ ("/" name "-") { print }' \
          "$TEMP_DIR/listing"
      )

      if [[ "${#MEMBERS[@]}" -ne 1 ]]; then
        echo "ERROR: Expected exactly one RPM for $PACKAGE_NAME; found ${#MEMBERS[@]}." >&2
        exit 1
      fi

      MEMBER="${MEMBERS[0]}"
      tar -xOzf "$TARBALL" "$MEMBER" > "$TEMP_DIR/package.rpm"

      [[ -s "$TEMP_DIR/package.rpm" ]] || {
        echo "ERROR: Empty RPM package: $PACKAGE_NAME" >&2
        exit 1
      }

      RPM_INFO="$(
        rpm -qp --qf '%{NAME}|%{VERSION}|%{RELEASE}|%{ARCH}\n' \
          "$TEMP_DIR/package.rpm"
      )"

      IFS='|' read -r ACTUAL_NAME ACTUAL_VERSION ACTUAL_RELEASE ACTUAL_ARCH \
        <<< "$RPM_INFO"

      if [[ "$ACTUAL_NAME" != "$PACKAGE_NAME" ||
            "$ACTUAL_ARCH" != "x86_64" ||
            "$ACTUAL_VERSION" != "$RELEASE_NO" ||
            "$ACTUAL_RELEASE" != *"$RELEASE_CANDIDATE"* ||
            "$ACTUAL_RELEASE" != *"$BUILD_NO"* ]]; then
        echo "ERROR: Invalid RPM metadata for $PACKAGE_NAME." >&2
        echo "RPM metadata: $RPM_INFO" >&2
        exit 1
      fi
      ;;
  esac
done

echo "PASS: FOSS installer metadata and package versions verified for $BUILD_OS."
