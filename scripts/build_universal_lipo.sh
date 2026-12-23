#!/bin/sh
# build_universal_lipo.sh —— 仅用 Command Line Tools 也能产出 Universal 包
# 先分别编译 x86_64 与 arm64，再用 lipo 合成单一二进制；不依赖 Xcode 的 xcbuild。
set -eu
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
APP_NAME="Banlance"
VERSION="3.0.5"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
UNI="$ROOT/.build-universal"
step() { printf '\033[1;36m==> %s\033[0m\n' "$1"; }

step "编译 x86_64"
swift build -c release --arch x86_64 --scratch-path "$ROOT/.build-x86" --product Banlance >/dev/null
swift build -c release --arch x86_64 --scratch-path "$ROOT/.build-x86" --product banlanced >/dev/null
BX="$(swift build -c release --arch x86_64 --scratch-path "$ROOT/.build-x86" --show-bin-path)"

step "编译 arm64"
swift build -c release --arch arm64 --scratch-path "$ROOT/.build-arm" --product Banlance >/dev/null
swift build -c release --arch arm64 --scratch-path "$ROOT/.build-arm" --product banlanced >/dev/null
BA="$(swift build -c release --arch arm64 --scratch-path "$ROOT/.build-arm" --show-bin-path)"

step "lipo 合并"
rm -rf "$UNI"; mkdir -p "$UNI"
lipo -create "$BX/Banlance" "$BA/Banlance" -output "$UNI/Banlance"
lipo -create "$BX/banlanced" "$BA/banlanced" -output "$UNI/banlanced"
for f in Banlance banlanced; do echo "    $f: $(lipo -archs "$UNI/$f")"; done

step "组装 .app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" \
         "$APP/Contents/Library/PrivilegedHelperTools" "$APP/Contents/Library/LaunchDaemons"
cp "$UNI/Banlance" "$APP/Contents/MacOS/Banlance"
cp "$UNI/banlanced" "$APP/Contents/Library/PrivilegedHelperTools/com.banlance.helper"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist" >/dev/null 2>&1
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${VERSION//./}" "$APP/Contents/Info.plist" >/dev/null 2>&1
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
if [ -d "$ROOT/Resources/en.lproj" ]; then
    mkdir -p "$APP/Contents/Resources/en.lproj"
    cp "$ROOT/Resources/en.lproj/Localizable.strings" "$APP/Contents/Resources/en.lproj/Localizable.strings"
fi
if [ -f "$ROOT/SPONSORS.md" ]; then
    cp "$ROOT/SPONSORS.md" "$APP/Contents/Resources/SPONSORS.md"
fi
if [ -f "$ROOT/Resources/author-avatar.png" ]; then
    cp "$ROOT/Resources/author-avatar.png" "$APP/Contents/Resources/author-avatar.png"
fi
if [ -d "$ROOT/Resources/author-qr" ]; then
    mkdir -p "$APP/Contents/Resources/author-qr"
    cp "$ROOT/Resources/author-qr/"*.png "$APP/Contents/Resources/author-qr/"
fi
cp "$ROOT/Resources/com.banlance.helper.plist" "$APP/Contents/Library/LaunchDaemons/com.banlance.helper.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp "$ROOT/scripts/install-helper.sh" "$APP/Contents/Resources/install-helper.sh"
cp "$ROOT/scripts/uninstall-helper.sh" "$APP/Contents/Resources/uninstall-helper.sh"
cp "$ROOT/scripts/diagnose-helper.sh" "$APP/Contents/Resources/diagnose-helper.sh" 2>/dev/null || true
cp "$ROOT/scripts/support-report.sh" "$APP/Contents/Resources/support-report.sh" 2>/dev/null || true
chmod 755 "$APP/Contents/Resources/"*.sh
for doc in LICENSE THIRD_PARTY_NOTICES.md; do
    if [ -f "$ROOT/$doc" ]; then cp "$ROOT/$doc" "$APP/Contents/Resources/$doc"; fi
done

step "ad-hoc 代码签名"
codesign --force --sign - --identifier com.banlance.helper --timestamp=none "$APP/Contents/Library/PrivilegedHelperTools/com.banlance.helper"
codesign --force --sign - --identifier com.banlance.app --timestamp=none "$APP"
codesign --verify --deep --strict --verbose=2 "$APP" 2>&1 | sed 's/^/    /'

step "打包 ZIP 与 DMG"
ZIP="$DIST/Banlance-$VERSION-macOS-universal.zip"
DMG="$DIST/Banlance-$VERSION-macOS-universal.dmg"
rm -f "$ZIP" "$DMG"
ditto -c -k --keepParent "$APP" "$ZIP"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
mkdir -p "$STAGE/使用前必读"
cp "$ROOT/LICENSE" "$STAGE/使用前必读/" 2>/dev/null || true
cp "$ROOT/THIRD_PARTY_NOTICES.md" "$STAGE/使用前必读/" 2>/dev/null || true
hdiutil create -volname "衡 Banlance $VERSION (Universal)" -srcfolder "$STAGE" -ov -format UDZO -quiet "$DMG"
rm -rf "$STAGE"

step "发版断言"
sh "$ROOT/scripts/check-release.sh" "$DIST" || { printf '\033[31m发版断言未通过，已中止\033[0m\n'; exit 1; }

step "完成"
echo "应用：$APP"
echo "压缩包：$ZIP"
echo "安装镜像：$DMG"
echo "架构：$(lipo -archs "$APP/Contents/MacOS/Banlance")"
