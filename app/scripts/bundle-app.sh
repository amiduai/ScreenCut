#!/usr/bin/env bash
set -euo pipefail

APP_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$APP_ROOT/dist"
APP_BUNDLE="$DIST_DIR/ScreenCut.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"
ICON_SRC="$APP_ROOT/Resources/AppIcon.icns"

cd "$APP_ROOT"
echo "Building ScreenCutApp (release)..."
swift build -c release --product ScreenCutApp

BIN_PATH="$APP_ROOT/.build/release/ScreenCutApp"
if [[ ! -f "$BIN_PATH" ]]; then
  echo "Binary not found at $BIN_PATH" >&2
  exit 1
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS" "$RESOURCES"
cp "$BIN_PATH" "$MACOS/ScreenCutApp"
chmod +x "$MACOS/ScreenCutApp"

if [[ -f "$ICON_SRC" ]]; then
  cp "$ICON_SRC" "$RESOURCES/AppIcon.icns"
  echo "Embedded AppIcon.icns"
fi

cat > "$CONTENTS/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleDisplayName</key>
  <string>ScreenCut</string>
  <key>CFBundleExecutable</key>
  <string>ScreenCutApp</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>com.screencut.studio</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>ScreenCut</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.8.4</string>
  <key>CFBundleVersion</key>
  <string>13</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.video</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSScreenCaptureUsageDescription</key>
  <string>ScreenCut 需要录屏权限来采集屏幕画面与系统音频。</string>
  <key>NSMicrophoneUsageDescription</key>
  <string>ScreenCut 需要麦克风权限来录制解说人声。</string>
  <key>NSCameraUsageDescription</key>
  <string>ScreenCut 需要摄像头权限来录制画中画。</string>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key>
      <string>ScreenCut Project</string>
      <key>CFBundleTypeIconFile</key>
      <string>AppIcon</string>
      <key>CFBundleTypeExtensions</key>
      <array>
        <string>screencut</string>
      </array>
      <key>CFBundleTypeRole</key>
      <string>Editor</string>
      <key>LSTypeIsPackage</key>
      <true/>
    </dict>
  </array>
</dict>
</plist>
EOF

echo "APPL????" > "$CONTENTS/PkgInfo"

if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP_BUNDLE"
fi

# 刷新 Finder/LaunchServices 图标缓存提示
touch "$APP_BUNDLE"

echo "Bundled: $APP_BUNDLE"
