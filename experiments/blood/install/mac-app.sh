#!/bin/sh
# Packs a finished build into `Mluva Blood.app` on a Mac: `mac-app.sh [folder]`, by default into build/.
# Run tools/setup and ./build.sh before. It installs and opens nothing; the signature is for this Mac only.
set -eu
here=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd); cd "$here"
app="${1:-build}/Mluva Blood.app"
version=$(sed -n 's/^ *version: "\(.*\)"/\1/p' app/package.blood)
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp build/mluva-blood "$app/Contents/MacOS/"
cp ../../docs/brand/svg/mluva-mark-symbolic.svg "$app/Contents/Resources/MenuBarMark.svg"
cp -R build/JetBrainsMono-*.ttf build/OFL.txt build/phone "$app/Contents/Resources/"
printf 'APPL????' > "$app/Contents/PkgInfo"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleDisplayName</key><string>Mluva Blood</string>
    <key>CFBundleExecutable</key><string>mluva-blood</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIdentifier</key><string>cz.mluva.Blood</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>Mluva Blood</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <!-- It lives in the menu bar and not in the Dock. -->
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>Apache License 2.0</string>
    <key>NSMicrophoneUsageDescription</key><string>Mluva records your voice only while you dictate, to turn it into text.</string>
    <key>NSSupportsAutomaticTermination</key><false/>
    <!-- A speech server on this computer may be plain; the app itself refuses other plain addresses. -->
    <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict>
</plist>
PLIST
icons=$(mktemp -d); trap 'rm -rf "$icons"' EXIT
mkdir "$icons/AppIcon.iconset"
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    name="icon_${size}x$size"; [ $scale = 1 ] || name="$name@2x"
    sips -z $((size * scale)) $((size * scale)) ../../docs/brand/png/mluva-mark-1024.png --out "$icons/AppIcon.iconset/$name.png" >/dev/null
  done
done
iconutil -c icns "$icons/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --options runtime --entitlements ../../macos/Resources/Mluva.entitlements --identifier cz.mluva.Blood --sign - "$app"
codesign --verify --strict "$app"
echo "$here/$app"
