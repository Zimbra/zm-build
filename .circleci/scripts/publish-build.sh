#!/usr/bin/env bash
set -e

echo "=================================================="
echo "Publishing zm-build packages and installer"
echo "=================================================="

# 1. Publish Linux packages (.deb / .rpm) to Nexus
if [ -d "BUILDS" ]; then
  mkdir -p dist_flat
  find BUILDS -type f \( -name "*.deb" -o -name "*.rpm" \) -exec cp {} dist_flat/ \;
  
  if [ -d "../zm-nexus" ]; then
    echo "Publishing packages to Nexus..."
    bash ../zm-nexus/scripts/publish-packages-to-nexus.sh "dist_flat"
  fi
fi

# 2. Upload installer tarball (.tgz) to OCI
if [ -n "$OCI_PAR_URL" ]; then
  TARBALL=$(find BUILDS -type f -name "zcs-*.tgz" | head -n 1)
  if [ -f "$TARBALL" ]; then
    FILENAME=$(basename "$TARBALL")
    TARGET_PATH="Zimbra/zm-build/${CIRCLE_BRANCH}-${CIRCLE_BUILD_NUM}/$FILENAME"
    echo "Uploading $FILENAME to OCI..."
    curl --fail -s -S --upload-file "$TARBALL" "${OCI_PAR_URL%/}/$TARGET_PATH"
    echo "PASS: Uploaded to $TARGET_PATH"
  fi
fi

echo "=================================================="
