#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export COPYFILE_DISABLE=1 MACOSX_DEPLOYMENT_TARGET=14.0
base="$PWD/.development"
mkdir -p "$base"
work=$(mktemp -d "$base/release.XXXXXX")
mkdir "$work/image"
cp CineLatch.swift Installer.swift Projects.swift Menus.swift Guide.txt CineLatch.icns build.sh "$work/"
SWIFT_CACHE="$base/dmg-module-cache" bash "$work/build.sh"
app="$work/image/CineLatch.app"
mv "$work/CineLatch.app" "$app"
dst="$app/Contents/Resources/Editor"
mkdir -p "$dst/Assets.xcassets/AppIcon.appiconset"
cp Assets.xcassets/AppIcon.appiconset/icon_{32x32,128x128}@2x.png "$dst/Assets.xcassets/AppIcon.appiconset/"
cp LICENSE BRAND.md index.html app.js style.css editor.py media.py packages.py transcribe.py runtime.sh runtime.lock "$dst/"
/usr/libexec/PlistBuddy -c "Add :LSMinimumSystemVersion string 14.0" "$app/Contents/Info.plist"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
cd "$work/image"
xattr -cr CineLatch.app
codesign --force --sign - CineLatch.app
codesign --verify --strict --deep CineLatch.app
ln -s /Applications Applications
cd "$work"
file="CineLatch-$version-arm64.dmg"
hdiutil create -volname CineLatch -fs HFS+ -srcfolder image -format UDZO "$file"
hdiutil verify "$file"
shasum -a 256 "$file" > "$file.sha256"
echo "$work/$file"
