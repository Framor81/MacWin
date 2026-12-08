#!/bin/sh
# Build MacWin.app and a zip of it for release.
# Usage: scripts/build-app.sh [OUTPUT_DIR]   (default: dist)
set -eu

cd "$(dirname "$0")/.."
out="${1:-dist}"
version=$(sed -n 's/^public let version = "\(.*\)"/\1/p' Sources/MacWinKit/Paths.swift)

swift build -c release --arch arm64 --product MacWinApp
swift build -c release --arch arm64 --product macwin
bin=$(swift build -c release --arch arm64 --show-bin-path)

app="$out/MacWin.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources/profiles"
cp "$bin/MacWinApp" "$app/Contents/MacOS/MacWin"
cp "$bin/macwin" "$app/Contents/Helpers/macwin"
cp profiles/*.json "$app/Contents/Resources/profiles/"

# Icon, drawn by a script so the repository holds no binary art.
icons=$(mktemp -d)
swift scripts/make-icon.swift "$icons/icon.png"
mkdir "$icons/AppIcon.iconset"
for px in 16 32 128 256 512; do
    sips -z $px $px "$icons/icon.png" --out "$icons/AppIcon.iconset/icon_${px}x${px}.png" >/dev/null
    sips -z $((px * 2)) $((px * 2)) "$icons/icon.png" --out "$icons/AppIcon.iconset/icon_${px}x${px}@2x.png" >/dev/null
done
iconutil -c icns "$icons/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
rm -rf "$icons"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>MacWin</string>
    <key>CFBundleDisplayName</key><string>MacWin</string>
    <key>CFBundleIdentifier</key><string>io.github.framor81.macwin</string>
    <key>CFBundleExecutable</key><string>MacWin</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSMicrophoneUsageDescription</key><string>Games you start from MacWin use the microphone for in-game voice chat.</string>
</dict>
</plist>
PLIST

# Ad-hoc signature: Apple Silicon requires one. Not notarized, so macOS asks once (Open Anyway).
codesign --force --sign - "$app/Contents/Helpers/macwin"
# Ad-hoc signatures identify an app by the hash of this exact build, so macOS would forget the
# microphone permission after every update. Pin the app's identity to its bundle ID instead.
codesign --force --sign - -r='designated => identifier "io.github.framor81.macwin"' "$app"

zip="$out/MacWin-$version.zip"
rm -f "$zip"
ditto -c -k --keepParent --norsrc --noextattr "$app" "$zip"
# The same zip under a fixed name, so the README's link (releases/latest/download/MacWin.zip) downloads
# the newest MacWin straight away. The in-app updater ignores it: it reads the versioned MacWin-*.zip.
cp "$zip" "$out/MacWin.zip"
(cd "$out" && shasum -a 256 "$(basename "$zip")" MacWin.zip > SHA256SUMS)
echo "Built $app ($(du -sh "$app" | cut -f1)) and $zip ($(du -h "$zip" | cut -f1))"
