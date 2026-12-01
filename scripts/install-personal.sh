#!/usr/bin/env bash
# Builds this fork's Release, replaces /Applications/Notchi.app and re-signs it ad hoc.
# Personal-branch only: the upstream build is signed with the author's Developer ID, which this Mac doesn't have.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED="${NOTCHI_DERIVED_DATA:-$HOME/Library/Developer/Xcode/DerivedData/notchi-personal}"
APP="/Applications/Notchi.app"
ENTITLEMENTS="$(mktemp -t notchi-entitlements).plist"

cat > "$ENTITLEMENTS" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><false/></dict></plist>
PLIST

echo "==> Building Release"
xcodebuild -project "$REPO_ROOT/notchi/notchi.xcodeproj" -scheme notchi -configuration Release \
    -derivedDataPath "$DERIVED" -destination 'platform=macOS' \
    -scmProvider system -skipPackagePluginValidation -skipMacroValidation \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build -quiet

echo "==> Quitting Notchi"
osascript -e 'quit app "Notchi"' 2>/dev/null || true
for _ in $(seq 1 10); do
    pgrep -f "$APP/Contents/MacOS/notchi" >/dev/null || break
    sleep 1
done

echo "==> Installing to $APP"
rm -rf "$APP"
ditto "$DERIVED/Build/Products/Release/notchi.app" "$APP"

# Sparkle ships signed by its own team; an ad hoc app with hardened runtime refuses to load it,
# so both are re-signed ad hoc and without the runtime flag.
echo "==> Re-signing ad hoc"
codesign --force --deep --sign - "$APP/Contents/Frameworks/Sparkle.framework"
codesign --force --sign - --entitlements "$ENTITLEMENTS" "$APP"
codesign --verify --deep --strict "$APP"
rm -f "$ENTITLEMENTS"

echo "==> Launching"
open -a "$APP"
