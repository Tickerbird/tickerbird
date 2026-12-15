#!/bin/zsh
# Builds Tickerbird on this Mac and installs it. Run again any time to update.
#   zsh install.sh              -> /Applications (or ~/Applications without admin rights)
#   APP_DIR=/some/folder zsh install.sh   -> another folder
#   NO_OPEN=1 zsh install.sh    -> do not start the app afterwards
set -e
cd "$(dirname "$0")"
VERSION=1.7.0
BUNDLE_ID=app.tickerbird.open
fail() { echo "\n❌ $1" >&2; exit 1 }

[[ $(uname) == Darwin ]] || fail "Tickerbird is a macOS app and only runs on a Mac."
(( $(sw_vers -productVersion | cut -d. -f1) >= 14 )) || fail "Tickerbird needs macOS 14 (Sonoma) or newer. You have $(sw_vers -productVersion)."

if ! xcode-select -p >/dev/null 2>&1; then
    xcode-select --install 2>/dev/null || true
    fail "Apple's free Command Line Tools are missing. A window to install them has just opened.
   Click Install, wait until it is finished, then run this command again."
fi
xcrun --find swift >/dev/null 2>&1 || fail "Swift was not found. Run: xcode-select --install"

if [[ -z "$APP_DIR" ]]; then
    APP_DIR=/Applications
    [[ -w $APP_DIR ]] || APP_DIR="$HOME/Applications"
fi
mkdir -p "$APP_DIR"
DEST="$APP_DIR/Tickerbird.app"
if [[ -e "$DEST" ]]; then
    OLD=$(plutil -extract CFBundleIdentifier raw "$DEST/Contents/Info.plist" 2>/dev/null || true)
    [[ "$OLD" == "$BUNDLE_ID" ]] || fail "$DEST is a different app. Move it away first, or run: APP_DIR=~/Applications zsh install.sh"
fi

echo "① Building Tickerbird (1–3 minutes the first time) …"
LOG=$(mktemp)
swift build -c release >"$LOG" 2>&1 || { tail -30 "$LOG" >&2; fail "The build failed. Full log: $LOG
   Often fixed by updating the Command Line Tools in System Settings → General → Software Update." }
BIN="$(swift build -c release --show-bin-path)/Tickerbird"

echo "② Putting the app together …"
APP=build/Tickerbird.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/i18n"
cp "$BIN" "$APP/Contents/MacOS/Tickerbird"
cp Resources/i18n/*.txt "$APP/Contents/Resources/i18n/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleName</key><string>Tickerbird</string>
  <key>CFBundleDisplayName</key><string>Tickerbird</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>Tickerbird</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleDocumentTypes</key>
  <array><dict>
    <key>CFBundleTypeName</key><string>Portfolio CSV</string>
    <key>CFBundleTypeRole</key><string>Viewer</string>
    <key>LSHandlerRank</key><string>Alternate</string>
    <key>LSItemContentTypes</key><array><string>public.comma-separated-values-text</string><string>public.json</string><string>public.plain-text</string></array>
  </dict></array>
</dict></plist>
PLIST
xattr -cr "$APP"                        # files from a downloaded ZIP carry a quarantine flag
codesign --force --sign - "$APP" 2>/dev/null
codesign --verify "$APP" || fail "Signing the app failed."

echo "③ Installing to $APP_DIR …"
osascript -e "quit app id \"$BUNDLE_ID\"" >/dev/null 2>&1 || true
sleep 1
rm -rf "$DEST" && ditto "$APP" "$DEST" || fail "Could not write to $APP_DIR. Try: APP_DIR=~/Applications zsh install.sh"
[[ -n "$NO_OPEN" ]] || open "$DEST"
echo "\n✅ Done. Look for the chart line in the menu bar (top right) or press ⌥⌘S."
