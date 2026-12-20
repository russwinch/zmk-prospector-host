#!/bin/sh
# Builds "Prospector Host.app" into build/ and, outside CI, copies it to
# /Applications when the copy there is missing or differs. Needs Xcode or
# its command line tools (xcode-select --install). VERSION sets the app's
# version; a release build gets it from the App workflow. SIGN_IDENTITY (a
# certificate's SHA-1, from a keychain in the search list) signs it with that
# certificate, as releases are, so macOS sees each update as the same app
# (Open at Login stays on); without it the app is signed ad hoc.
set -eu
cd "$(dirname "$0")"
version="${VERSION:-0.0}"

swift build -c release
app="build/Prospector Host.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/ProspectorHost" "$app/Contents/MacOS/ProspectorHost"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Prospector Host</string>
    <key>CFBundleDisplayName</key><string>Prospector Host</string>
    <key>CFBundleIdentifier</key><string>com.github.russwinch.zmk-prospector-host</string>
    <key>CFBundleExecutable</key><string>ProspectorHost</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign "${SIGN_IDENTITY:--}" "$app"
codesign --display --requirements - "$app" 2>&1 | grep designated
echo "Built $PWD/$app ($version)"

installed="/Applications/Prospector Host.app"
if [ -n "${CI:-}" ]; then
    exit 0
fi
if diff -rq "$app" "$installed" >/dev/null 2>&1; then
    echo "$installed is already this build"
else
    rm -rf "$installed"
    cp -R "$app" "$installed"
    echo "Installed $installed"
fi
