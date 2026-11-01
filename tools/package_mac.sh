#!/bin/bash
# 打包 macOS 版：导出 → ad-hoc 签名 → 打 dmg。
# 为什么必须签名：Godot 导出的 app 自带 Godot 团队的 Developer ID 签名，
# 但导出过程会写入 .pck 和改 Info.plist，签名因此失效；对方 Mac 上双击会报
# 「已损坏，无法打开」（这是 Gatekeeper 对签名无效包的说法，右键打开也救不了）。
# 重新做 ad-hoc 签名后，提示会变成「无法验证开发者」，右键 → 打开即可。
set -euo pipefail

cd "$(dirname "$0")/.."
G=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
APP="/Applications/喷气小汽车.app"
DMG="dist/喷气小汽车-v0.3.dmg"
BUNDLE_ID="io.github.jetcarcity.game"

echo "== 1/4 导出 =="
pkill -f "喷气小汽车" 2>/dev/null || true
"$G" --headless --path . --export-release "macOS" "$APP" >/dev/null

echo "== 2/4 ad-hoc 签名 =="
codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP"
codesign -v --verbose=2 "$APP" 2>&1 | tail -2

echo "== 3/4 打 dmg =="
rm -rf dist/staging && mkdir -p dist/staging
cp -R "$APP" dist/staging/
cp dist/安装说明-v0.3.txt dist/staging/安装说明.txt
hdiutil create -volname "喷气小汽车 v0.3" -srcfolder dist/staging -ov -format UDZO "$DMG" >/dev/null
rm -rf dist/staging

echo "== 4/4 校验（挂载→拷出→验签名→跑一帧） =="
DEST=/tmp/jetcar_dmg_check
hdiutil attach -nobrowse -readonly "$DMG" >/dev/null
rm -rf "$DEST" && mkdir -p "$DEST"
cp -R "/Volumes/喷气小汽车 v0.3/喷气小汽车.app" "$DEST/"
hdiutil detach "/Volumes/喷气小汽车 v0.3" >/dev/null
codesign -v --verbose=2 "$DEST/喷气小汽车.app" 2>&1 | tail -1
"$DEST/喷气小汽车.app/Contents/MacOS/喷气小汽车" -- --shot=/tmp/jetcar_dmg_check.png 2>&1 | grep SHOT_SAVED
rm -rf "$DEST"
ls -lh "$DMG"
