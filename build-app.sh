#!/bin/bash
# 编译并打包成 BarNest.app
set -e
cd "$(dirname "$0")"

APP="BarNest.app"
BIN="ServiceMonitor"   # SwiftPM 产物名（可执行文件内部名），不影响展示名

echo "▸ 编译 (release)…"
swift build -c release

echo "▸ 打包 $APP …"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"

cp ".build/release/$BIN" "$APP/Contents/MacOS/$BIN"
[ -f "Resources/AppIcon.icns" ] && cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>BarNest</string>
    <key>CFBundleDisplayName</key>     <string>BarNest</string>
    <key>CFBundleExecutable</key>      <string>ServiceMonitor</string>
    <key>CFBundleIdentifier</key>      <string>com.local.barnest</string>
    <key>CFBundleIconFile</key>        <string>AppIcon</string>
    <key>CFBundleVersion</key>         <string>1.0</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>LSMinimumSystemVersion</key>  <string>26.0</string>
    <key>NSPrincipalClass</key>        <string>NSApplication</string>
    <key>NSHighResolutionCapable</key> <true/>
    <key>LSUIElement</key>             <true/>
    <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
</dict>
</plist>
PLIST

# 本地临时签名（不加 --deep，单可执行文件无需深度递归，更快）
codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "✓ 已生成 $(pwd)/$APP"
echo "  运行: open $APP"
