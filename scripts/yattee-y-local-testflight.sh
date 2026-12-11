#!/bin/bash
# Yattee Y: build and upload one platform to TestFlight on this Mac, the fallback for when
# GitHub's xcode-27 runners are unavailable (see yattee-y-ci-watch.sh).
#   scripts/yattee-y-local-testflight.sh <ios|macos|tvos> <build number> [commit]
# Builds a clean checkout of <commit> (default HEAD) in a temporary worktree, with the same
# signing as the CI workflow: iOS archives with automatic signing, macOS/tvOS archive ad-hoc
# and the export re-signs with cloud-managed distribution certificates.
# The App Store Connect key is read from outside the repo (~/.appstoreconnect/<profile>.env);
# nothing secret lives here.
set -euo pipefail
PLATFORM=${1:?ios|macos|tvos}
BUILD=${2:?build number}
REPO=$(cd "$(dirname "$0")/.." && pwd)
COMMIT=$(git -C "$REPO" rev-parse "${3:-HEAD}")
ASC_PROFILE=${ASC_PROFILE:-home-app}

. ~/.appstoreconnect/$ASC_PROFILE.env
KEY=~/.appstoreconnect/private_keys/AuthKey_"$ASC_KEY_ID".p8
[ -f "$KEY" ] || { echo "API key missing for profile $ASC_PROFILE"; exit 1; }
AUTH=(-allowProvisioningUpdates -authenticationKeyPath "$KEY" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")

case "$PLATFORM" in
  ios)   DEST='generic/platform=iOS';   SIGN=() ;;
  # Locally the Mac app's entitlements (iCloud) need a profile; automatic signing gets one.
  macos) DEST='generic/platform=macOS'; SIGN=() ;;
  tvos)  DEST='generic/platform=tvOS';  SIGN=(CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- PROVISIONING_PROFILE_SPECIFIER= AD_HOC_CODE_SIGNING_ALLOWED=YES) ;;
  *) echo "unknown platform $PLATFORM"; exit 2 ;;
esac

# Homebrew's rsync breaks the IPA export ("Copy failed").
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
WORK=$(mktemp -d "${TMPDIR:-/tmp}/yattee-y-local.XXXXXX")
cleanup() { git -C "$REPO" worktree remove --force "$WORK/src" 2>/dev/null || true; rm -rf "$WORK"; }
trap cleanup EXIT

git -C "$REPO" worktree add --detach "$WORK/src" "$COMMIT" >/dev/null
cd "$WORK/src"
sed -i '' "s/CURRENT_PROJECT_VERSION = [0-9]*/CURRENT_PROJECT_VERSION = $BUILD/" Yattee.xcodeproj/project.pbxproj
VERSION=$(sed -n 's/.*MARKETING_VERSION = \(.*\);/\1/p' Yattee.xcodeproj/project.pbxproj | head -1)
echo "$PLATFORM $VERSION ($BUILD) from ${COMMIT:0:8}"

set -o pipefail
xcodebuild archive -project Yattee.xcodeproj -scheme Yattee -configuration Release \
  -destination "$DEST" -archivePath "$WORK/app.xcarchive" -derivedDataPath "$WORK/dd" \
  "${AUTH[@]}" ${SIGN[@]+"${SIGN[@]}"} > "$WORK/build.log" 2>&1 || {
    grep -E "error:|failed" "$WORK/build.log" | sort -u | head -40; exit 1; }

cat > "$WORK/ExportOptions.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>234Y5MB95R</string>
  <key>signingStyle</key><string>automatic</string>
  <key>testFlightInternalTestingOnly</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
</dict>
</plist>
PLIST
xcodebuild -exportArchive -archivePath "$WORK/app.xcarchive" -exportPath "$WORK/export" \
  -exportOptionsPlist "$WORK/ExportOptions.plist" "${AUTH[@]}" > "$WORK/export.log" 2>&1 || {
    grep -iE "error|fail" "$WORK/export.log" | sort -u | head -40; exit 1; }
grep -E "Upload succeeded|EXPORT SUCCEEDED" "$WORK/export.log" | tail -2
echo "$PLATFORM $VERSION ($BUILD) uploaded"
