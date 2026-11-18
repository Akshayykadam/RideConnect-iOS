#!/bin/bash
set -e

echo "=========================================="
echo " Packaging Sideloadly-Optimized IPA Build"
echo "=========================================="

PROJECT_DIR="/Users/akshaykadam/Documents/Apps/KTM Navigation App Ios"
BUILD_DIR="$PROJECT_DIR/build"
DERIVED_DATA="$BUILD_DIR/DerivedData"

cd "$PROJECT_DIR"

# 1. Clean previous staging artifacts
rm -rf "$BUILD_DIR/ipa_staging" "$PROJECT_DIR/RideConnect.ipa" "$PROJECT_DIR/KTMNavigationApp.ipa"

echo "Building Release for generic/platform=iOS..."
xcodebuild -scheme KTMNavigationApp \
           -configuration Release \
           -destination 'generic/platform=iOS' \
           -derivedDataPath "$DERIVED_DATA" \
           CODE_SIGNING_ALLOWED=NO \
           CODE_SIGNING_REQUIRED=NO \
           CODE_SIGN_IDENTITY="" \
           -quiet

# 2. Package Clean Sideloadly IPA
echo "Packaging Sideloadly-ready IPA..."
mkdir -p "$BUILD_DIR/ipa_staging/Payload"
cp -R "$DERIVED_DATA/Build/Products/Release-iphoneos/KTMNavigationApp.app" "$BUILD_DIR/ipa_staging/Payload/"

# Strip stale code signature directories so Sideloadly can cleanly re-sign
find "$BUILD_DIR/ipa_staging/Payload" -name "_CodeSignature" -exec rm -rf {} + 2>/dev/null || true

cd "$BUILD_DIR/ipa_staging"
zip -r -q "$PROJECT_DIR/RideConnect.ipa" Payload
cd "$PROJECT_DIR"
rm -rf "$BUILD_DIR/ipa_staging"

# Mirror to KTMNavigationApp.ipa & Desktop
cp "$PROJECT_DIR/RideConnect.ipa" "$PROJECT_DIR/KTMNavigationApp.ipa"
cp "$PROJECT_DIR/RideConnect.ipa" "$HOME/Desktop/RideConnect.ipa"
cp "$PROJECT_DIR/RideConnect.ipa" "$HOME/Desktop/KTMNavigationApp.ipa"

echo "✅ Generated Sideloadly IPA: $PROJECT_DIR/RideConnect.ipa ($(du -h "$PROJECT_DIR/RideConnect.ipa" | cut -f1))"
echo "✅ Copied to Desktop: $HOME/Desktop/RideConnect.ipa"
echo "=========================================="
