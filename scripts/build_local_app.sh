#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
base="/Applications/OpenOats.app"
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$base/Contents/Info.plist")" = 2.2.0
build=".build-v2"
app="dist/OpenOats.app/Contents"
mkdir -p "$build" "$app/MacOS" "$app/Resources"
src=OpenOats/Sources
flags=(-swift-version 6 -target arm64-apple-macos14.2 -parse-as-library)
for module in OatsCore OatsCapture; do
    swiftc "${flags[@]}" -I "$build" -emit-module -emit-library -static -module-name "$module" "$src/$module/"*.swift -o "$build/lib$module.a"
done
ditto "$base/Contents/Frameworks" "$app/Frameworks"
swiftc "${flags[@]}" -I "$build" -L "$build" -lOatsCapture -lOatsCore \
    -F "$app/Frameworks" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    "$src/OpenOats/"*.swift -o "$app/MacOS/OpenOats"
cp "$src/OpenOats/Info.plist" "$app/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleShortVersionString 2.2.0' "$app/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleVersion 2.2.0' "$app/Info.plist"
cp "$base/Contents/PkgInfo" "$app/PkgInfo"
cp "$base/Contents/MacOS/oats" "$app/MacOS/oats"
ditto "$base/Contents/Resources" "$app/Resources"
bash scripts/package_workspace_mcp.sh "dist/OpenOats.app"
codesign --force --entitlements "$src/OpenOats/OpenOats.entitlements" --sign - "dist/OpenOats.app"
codesign --verify --deep --strict "dist/OpenOats.app"
