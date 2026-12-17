#!/bin/zsh
# Builds Cadre Photo and uploads it to App Store Connect, from the command line,
# with no signing certificate on this Mac: the archive is built unsigned, then
# Apple's cloud signing signs it during the upload.
#
# Needs an App Store Connect API key (Users and Access › Integrations › App Store
# Connect API, Team key, Admin role). Keep it outside the repository:
#   ~/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8
#   ~/.appstoreconnect/cadrephoto.env, with:
#       ASC_KEY_ID=<key id>
#       ASC_ISSUER_ID=<issuer id>
#
# The build number goes up by itself on every upload (App Store Connect picks
# the next free one). Then choose the build in App Store Connect and submit.
#
# Usage: ipad-app/release.sh
set -euo pipefail

DIR="${0:A:h}"
ENV="$HOME/.appstoreconnect/cadrephoto.env"
[[ -f "$ENV" ]] || { echo "Missing $ENV (ASC_KEY_ID, ASC_ISSUER_ID)." >&2; exit 1; }
source "$ENV"
KEY="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
[[ -f "$KEY" ]] || { echo "Missing $KEY." >&2; exit 1; }

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
TEAM=$(awk '/DEVELOPMENT_TEAM:/ {print $2; exit}' "$DIR/project.yml")
OUT="$DIR/build/release"
ARCHIVE="$OUT/CadrePhoto.xcarchive"
AUTH=(-allowProvisioningUpdates
      -authenticationKeyPath "$KEY"
      -authenticationKeyID "$ASC_KEY_ID"
      -authenticationKeyIssuerID "$ASC_ISSUER_ID")

rm -rf "$OUT"
mkdir -p "$OUT"
cd "$DIR"
xcodegen generate --quiet

echo "Archiving…"
xcodebuild archive -quiet \
  -project CadrePhoto.xcodeproj -scheme CadrePhoto -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
  CODE_SIGNING_ALLOWED=NO

cat > "$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><true/>
  <key>uploadSymbols</key><true/>
</dict>
</plist>
EOF

echo "Signing in the cloud and uploading…"
xcodebuild -exportArchive -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" -exportPath "$OUT/export" "${AUTH[@]}"

echo "Uploaded. The build shows up in App Store Connect within 10 to 30 minutes."
