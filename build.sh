#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p CineLatch.app/Contents/{MacOS,Resources}
cp Guide.txt CineLatch.app/Contents/Resources/Guide.txt
cp CineLatch.icns CineLatch.app/Contents/Resources/CineLatch.icns
cat > CineLatch.app/Contents/Info.plist <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>ai.llcortex.cinelatch</string>
<key>CFBundleExecutable</key><string>CineLatch</string>
<key>CFBundleName</key><string>CineLatch</string>
<key>CineLatchAuthor</key><string>Nishchay</string>
<key>CineLatchAuthorURL</key><string>https://github.com/nishchay7pixels</string>
<key>NSHumanReadableCopyright</key><string>Created by Nishchay · © 2026 llcortex.ai</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>CineLatch.icns</string>
<key>CFBundleShortVersionString</key><string>1.1.1</string>
<key>CFBundleVersion</key><string>5</string>
<key>CFBundleDocumentTypes</key><array><dict>
<key>CFBundleTypeName</key><string>CineLatch Project</string>
<key>CFBundleTypeRole</key><string>Editor</string>
<key>LSHandlerRank</key><string>Owner</string>
<key>LSTypeIsPackage</key><true/>
<key>LSItemContentTypes</key><array><string>ai.llcortex.cinelatch.project</string><string>local.fridgemagnet.cutroom.project</string></array>
</dict></array>
<key>UTExportedTypeDeclarations</key><array><dict>
<key>UTTypeIdentifier</key><string>ai.llcortex.cinelatch.project</string>
<key>UTTypeDescription</key><string>CineLatch Project</string>
<key>UTTypeConformsTo</key><array><string>com.apple.package</string></array>
<key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>cinelatch</string></array></dict>
</dict></array>
<key>UTImportedTypeDeclarations</key><array><dict>
<key>UTTypeIdentifier</key><string>local.fridgemagnet.cutroom.project</string>
<key>UTTypeDescription</key><string>Legacy CineLatch Project</string>
<key>UTTypeConformsTo</key><array><string>com.apple.package</string></array>
<key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>cutroom</string></array></dict>
</dict></array>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
XML
mkdir -p .swift-cache
cp CineLatch.swift .swift-cache/main.swift
swiftc -module-cache-path "${SWIFT_CACHE:-$PWD/.swift-cache}" .swift-cache/main.swift Menus.swift Projects.swift Installer.swift -o CineLatch.app/Contents/MacOS/CineLatch
codesign -s - --force CineLatch.app
