#!/bin/zsh
# Builds dist/Widgix.dmg, ready to attach to a GitHub release.
#
#   ./make-dmg.sh
#
# The app is signed with your "Apple Development" certificate (see Config/) but it is not
# notarized, so the first time someone opens it macOS asks them to allow it in
# System Settings › Privacy & Security. The README explains how.

set -euo pipefail
cd "${0:A:h}"

LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
DERIVED_DATA=build.noindex/DerivedData
BUILT_APP=$DERIVED_DATA/Build/Products/Release/Widgix.app
STAGING=build.noindex/dmg
DMG=dist/Widgix.dmg

if [[ ! -f Config/Local.xcconfig ]]; then
  echo "Run ./install.sh once first: it creates Config/Local.xcconfig with your Team ID."
  exit 1
fi

echo "Building…"
xcodegen generate --quiet
# --timestamp keeps the signature valid after your certificate expires.
xcodebuild -project Widgix.xcodeproj -scheme Widgix -configuration Release \
  -destination "generic/platform=macOS" -derivedDataPath $DERIVED_DATA -quiet \
  OTHER_CODE_SIGN_FLAGS="--timestamp" build
codesign --verify --deep --strict $BUILT_APP

echo "Creating the disk image…"
rm -rf $STAGING && mkdir -p $STAGING dist
ditto $BUILT_APP $STAGING/Widgix.app
ln -s /Applications $STAGING/Applications   # so people can drag the app straight into it
rm -f $DMG
hdiutil create -volname Widgix -srcfolder $STAGING -format UDZO -fs HFS+ -ov -quiet $DMG

# Leave no stray copies registered with macOS (they would show up as a second Widgix).
$LSREGISTER -u $BUILT_APP 2>/dev/null || true
rm -rf $BUILT_APP $STAGING

echo "Done: $DMG ($(du -h $DMG | cut -f1 | tr -d ' '))"
