#!/bin/bash
set -euo pipefail

APP_NAME="ScreenRecorder"
BUNDLE_DIR="build/${APP_NAME}.app"

echo "Building ${APP_NAME} (release)..."
swift build -c release 2>&1

EXECUTABLE=$(swift build -c release --show-bin-path)/${APP_NAME}

echo "Creating app bundle..."
rm -rf "${BUNDLE_DIR}"
mkdir -p "${BUNDLE_DIR}/Contents/MacOS"
mkdir -p "${BUNDLE_DIR}/Contents/Resources"

cp "${EXECUTABLE}" "${BUNDLE_DIR}/Contents/MacOS/${APP_NAME}"
cp Resources/Info.plist "${BUNDLE_DIR}/Contents/Info.plist"

# Generate icon if needed, then copy
if [ ! -f build/AppIcon.icns ]; then
    python3 generate-icon.py
fi
cp build/AppIcon.icns "${BUNDLE_DIR}/Contents/Resources/AppIcon.icns"

# Add PkgInfo for proper macOS app identification
printf 'APPL????' > "${BUNDLE_DIR}/Contents/PkgInfo"

# Code sign with stable identity so TCC permissions persist across rebuilds
IDENTITY=$(security find-identity -v -p codesigning | head -1 | sed 's/.*"\(.*\)"/\1/')
if [ -n "$IDENTITY" ]; then
    codesign --force --sign "$IDENTITY" "${BUNDLE_DIR}"
else
    echo "Warning: No signing identity found, using ad-hoc (TCC will reset each build)"
    codesign --force --sign - "${BUNDLE_DIR}"
fi

echo ""
echo "Done! App bundle created at: ${BUNDLE_DIR}"
echo "You can open it with: open ${BUNDLE_DIR}"
