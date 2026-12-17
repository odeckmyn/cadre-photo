#!/bin/zsh
# Installs (or reinstalls) the nightly job: nightly.sh fills the album, then exports
# the day's photos to iCloud Drive. Its settings (person, album, count) are in config.sh.
#
# macOS does not let a bare `python3` started by launchd read the Photos library or
# control Photos. So the job is wrapped in a tiny AppleScript app,
# ~/Applications/CadrePhotoSync.app: macOS asks once for its permissions, and only
# that app gets them. launchd opens the app every night. Reinstalling rebuilds the
# app, and macOS may ask for its permissions again.
#
# Usage: ./install_launchd.sh [hour] [minute]
#        ./install_launchd.sh --uninstall
set -euo pipefail

LABEL="com.odeckmyn.cadrephoto.sync"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
APP="$HOME/Applications/CadrePhotoSync.app"
LOG_DIR="$HOME/Library/Logs/CadrePhoto"
SCRIPT="${0:A:h}/nightly.sh"

if [[ "${1:-}" == "--uninstall" ]]; then
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  rm -f "$PLIST"
  rm -rf "$APP"
  echo "Désinstallé."
  exit 0
fi

HOUR="${1:-23}"
MINUTE="${2:-30}"

mkdir -p "$LOG_DIR" "$HOME/Library/LaunchAgents" "$HOME/Applications"

# AppleScript string literal: escape backslashes and double quotes.
as_str() { local s="${1//\\/\\\\}"; print -r -- "\"${s//\"/\\\"}\""; }

COMMAND="/bin/zsh ${(q)SCRIPT} >> ${(q)LOG_DIR}/sync.log 2>&1"
SOURCE=$(mktemp -t cadrephoto).applescript
cat > "$SOURCE" <<EOF
do shell script $(as_str "$COMMAND")
EOF
rm -rf "$APP"
osacompile -o "$APP" "$SOURCE"
rm -f "$SOURCE"
# Run without a Dock icon.
/usr/libexec/PlistBuddy -c "Add :LSUIElement bool true" "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" 2>/dev/null

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/open</string>
    <string>-g</string>
    <string>-W</string>
    <string>$APP</string>
  </array>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Hour</key>
    <integer>$HOUR</integer>
    <key>Minute</key>
    <integer>$MINUTE</integer>
  </dict>
</dict>
</plist>
EOF

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "Installé : chaque jour à ${HOUR}h$(printf %02d $MINUTE) (réglages dans config.sh)."
echo "App : $APP"
echo "Journal : $LOG_DIR/sync.log"
echo "Lancer un essai tout de suite : launchctl kickstart gui/$(id -u)/$LABEL"
