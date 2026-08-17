#!/bin/bash
set -e

echo "=========================================="
echo " Packaging Sideloadly-Optimized IPA Build"
echo "=========================================="

PROJECT_DIR="/Users/akshaykadam/Documents/Apps/KTM Navigation App Ios"
BUILD_DIR="$PROJECT_DIR/build"
ARCHIVE_PATH="$BUILD_DIR/KTMNavigationApp.xcarchive"

cd "$PROJECT_DIR"

# 1. Clean previous archive & build artifacts to ensure fresh build
rm -rf "$ARCHIVE_PATH" "$BUILD_DIR/Payload" "$BUILD_DIR/KTMNavigationApp.ipa" "$BUILD_DIR/RideConnect.ipa"
mkdir -p "$BUILD_DIR"

echo "Archiving Release build with latest code changes..."
xcodebuild -project KTMNavigationApp.xcodeproj \
           -scheme KTMNavigationApp \
           -configuration Release \
           -sdk iphoneos archive \
           -archivePath "$ARCHIVE_PATH" \
           CODE_SIGNING_ALLOWED=NO \
           CODE_SIGNING_REQUIRED=NO \
           -quiet

# 2. Package Clean Sideloadly / AltStore IPA
echo "Packaging Sideloadly-optimized IPA..."
mkdir -p "$BUILD_DIR/Payload"
cp -R "$ARCHIVE_PATH/Products/Applications/KTMNavigationApp.app" "$BUILD_DIR/Payload/"

# Strip _CodeSignature and PlugIns folder to prevent Sideloadly 0% App ID provisioning hang
rm -rf "$BUILD_DIR/Payload/KTMNavigationApp.app/_CodeSignature"
rm -rf "$BUILD_DIR/Payload/KTMNavigationApp.app/PlugIns"

cd "$BUILD_DIR"
zip -r -9 KTMNavigationApp.ipa Payload > /dev/null
cp KTMNavigationApp.ipa RideConnect.ipa

echo "✅ Generated Sideloadly-Ready IPA: $BUILD_DIR/KTMNavigationApp.ipa ($(du -h KTMNavigationApp.ipa | cut -f1))"

# Copy to Project Root
cp "$BUILD_DIR/KTMNavigationApp.ipa" "$PROJECT_DIR/KTMNavigationApp.ipa"
cp "$BUILD_DIR/RideConnect.ipa" "$PROJECT_DIR/RideConnect.ipa"
echo "✅ Copied to Project Root: $PROJECT_DIR/RideConnect.ipa"

# Copy to Desktop
cp "$BUILD_DIR/KTMNavigationApp.ipa" "$HOME/Desktop/KTMNavigationApp.ipa"
cp "$BUILD_DIR/RideConnect.ipa" "$HOME/Desktop/RideConnect.ipa"
echo "✅ Copied to Desktop: $HOME/Desktop/RideConnect.ipa"

echo "=========================================="
