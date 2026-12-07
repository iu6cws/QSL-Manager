#!/bin/bash
# Builds "QSL Manager.app" (Apple Silicon) in ./build
set -e
cd "$(dirname "$0")"
swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/QSLManager"
APP="build/QSL Manager.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/QSLManager"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
[ -f Resources/QSL_Fronte_IU6CWS.png ] && cp Resources/QSL_Fronte_IU6CWS.png "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>QSL Manager</string>
  <key>CFBundleDisplayName</key><string>QSL Manager</string>
  <key>CFBundleIdentifier</key><string>it.iu6cws.QSLManager</string>
  <key>CFBundleExecutable</key><string>QSLManager</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.1.0</string>
  <key>CFBundleVersion</key><string>4</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 IU6CWS – Made with AI Claude by IU6CWS</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>CFBundleDevelopmentRegion</key><string>it</string>
  <key>CFBundleLocalizations</key><array><string>it</string><string>en</string></array>
</dict>
</plist>
PLIST
codesign --force --deep -s - "$APP"
echo "OK -> $APP"
