#!/bin/zsh
# Builds Widgix and installs it in /Applications.
#
#   ./install.sh
#
# Requires Xcode 27.3 or later and XcodeGen:  brew install xcodegen

set -euo pipefail
cd "${0:A:h}"

LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
# Spotlight skips .noindex folders, so the build copy doesn't show up as a second Widgix.
DERIVED_DATA=build.noindex/DerivedData
BUILT_APP=$DERIVED_DATA/Build/Products/Release/Widgix.app

if ! command -v xcodegen >/dev/null; then
  echo "XcodeGen is missing. Install it with:  brew install xcodegen"
  exit 1
fi

# First run: write your Team ID to Config/Local.xcconfig, taken from your development certificate.
if [[ ! -f Config/Local.xcconfig ]]; then
  # One line per team: "ABCDE12345 (Team name)".
  teams=("${(@f)$(security find-certificate -a -c "Apple Development" -p 2>/dev/null \
    | awk '/BEGIN CERT/{c=""} {c=c $0 "\n"} /END CERT/{cmd="openssl x509 -noout -subject"; printf "%s", c | cmd; close(cmd)}' \
    | sed -n 's/.*OU *= *\([A-Z0-9]\{10\}\).*O *= *\([^,]*\).*/\1 (\2)/p' | sort -u)}")
  teams=(${teams:#})   # drop the empty entry when there are none
  if (( ${#teams} == 0 )); then
    echo "Couldn't find an \"Apple Development\" certificate on this Mac."
    echo "Open Xcode › Settings › Accounts, sign in with your Apple ID, click \"Manage Certificates…\""
    echo "and add an Apple Development certificate. Then run this script again."
    echo "(Or copy Config/Local.example.xcconfig to Config/Local.xcconfig and enter your Team ID by hand.)"
    exit 1
  elif (( ${#teams} > 1 )); then
    echo "You have certificates from more than one team:"
    printf '  %s\n' "${teams[@]}"
    echo "Copy Config/Local.example.xcconfig to Config/Local.xcconfig, put the one you want"
    echo "in DEVELOPMENT_TEAM and run this script again."
    exit 1
  fi
  team=${teams[1]%% *}
  user=${USER:l}
  print "DEVELOPMENT_TEAM = $team\nBUNDLE_ID_PREFIX = com.${user//[^a-z0-9]/}" > Config/Local.xcconfig
  echo "Created Config/Local.xcconfig with your Team ID ($team)."
fi

echo "Building…"
xcodegen generate --quiet
xcodebuild -project Widgix.xcodeproj -scheme Widgix -configuration Release \
  -destination "generic/platform=macOS" -derivedDataPath $DERIVED_DATA -quiet build

echo "Installing in /Applications…"
pkill -x Widgix || true
rm -rf /Applications/Widgix.app
ditto $BUILT_APP /Applications/Widgix.app
# The widget runs in its own process. If the old one is still alive, macOS sees that its version
# doesn't match and stops refreshing the widget. It starts again by itself, with the new version.
pkill -x WidgixWidget || true

# Make sure macOS only knows about the copy in /Applications (otherwise Spotlight and the widget gallery show two).
$LSREGISTER -u $BUILT_APP 2>/dev/null || true
rm -rf $BUILT_APP
$LSREGISTER -f /Applications/Widgix.app

sleep 1   # right after quitting the app, `open` sometimes fails
open /Applications/Widgix.app
echo "Done. Add the widget: right-click the desktop › Edit Widgets… › Widgix."
