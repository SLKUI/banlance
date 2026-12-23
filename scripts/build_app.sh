#!/bin/sh
# build_app.sh —— 构建「衡 Banlance」macOS 应用（ad-hoc 签名）
# 用法：
#   sh scripts/build_app.sh              # 当前架构 Release + .app + .zip + .dmg
#   sh scripts/build_app.sh --arch x86_64   # 指定 Intel 版（等价：sh scripts/build_intel.sh）
#   sh scripts/build_app.sh --arch arm64    # 指定 Apple Silicon 版（等价：sh scripts/build_arm64.sh）
#   sh scripts/build_app.sh --universal     # Intel x86_64 + Apple Silicon arm64 通用二进制（等价：sh scripts/build_universal.sh；需完整 Xcode）
#   sh scripts/build_app.sh --skip-icon     # 跳过图标重绘
set -eu
cd "$(dirname "$0")/.."
ROOT="$(pwd)"

APP_NAME="Banlance"
VERSION="3.0.5"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
UNIVERSAL=0
SKIP_ICON=0
ARCH=""
while [ $# -gt 0 ]; do
    case "$1" in
        --universal) UNIVERSAL=1 ;;
        --skip-icon) SKIP_ICON=1 ;;
        --arch)
            shift
            ARCH="${1:-}"
            case "$ARCH" in
                x86_64|arm64) ;;
                *) echo "--arch 只支持 x86_64 或 arm64"; exit 2 ;;
            esac
            ;;
        *) echo "未知参数：$1"; exit 2 ;;
    esac
    shift
done

step() { printf '\033[1;36m==> %s\033[0m\n' "$1"; }

# ---------------------------------------------------------------------------
# 1) 图标（可选重绘）
# ---------------------------------------------------------------------------
if [ "$SKIP_ICON" = "0" ] && command -v swift >/dev/null 2>&1; then
    step "生成应用图标（1024 PNG → AppIcon.icns）"
    mkdir -p "$ROOT/Resources"
    swift "$ROOT/scripts/make_icon.swift" "$ROOT/Resources/icon_1024.png" >/dev/null
    ICONSET="$(mktemp -d)"
    for s in 16 32 128 256 512; do
        d=$((s * 2))
        sips -z "$s" "$s" "$ROOT/Resources/icon_1024.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
        sips -z "$d" "$d" "$ROOT/Resources/icon_1024.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$ROOT/Resources/AppIcon.icns"
    rm -rf "$ICONSET"
fi

# ---------------------------------------------------------------------------
# 2) 编译 Release
# ---------------------------------------------------------------------------
if [ "$UNIVERSAL" = "1" ]; then
    step "编译 Release（Universal：x86_64 + arm64）"
    swift build -c release --arch arm64 --arch x86_64 --product Banlance
    swift build -c release --arch arm64 --arch x86_64 --product banlanced
    BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
elif [ -n "$ARCH" ]; then
    step "编译 Release（指定架构：$ARCH）"
    swift build -c release --arch "$ARCH" --product Banlance
    swift build -c release --arch "$ARCH" --product banlanced
    BIN_DIR="$(swift build -c release --arch "$ARCH" --show-bin-path)"
else
    step "编译 Release（当前架构）"
    swift build -c release --product Banlance
    swift build -c release --product banlanced
    BIN_DIR="$(swift build -c release --show-bin-path)"
fi
[ -x "$BIN_DIR/Banlance" ] || { echo "未找到 $BIN_DIR/Banlance"; exit 1; }
[ -x "$BIN_DIR/banlanced" ] || { echo "未找到 $BIN_DIR/banlanced"; exit 1; }

# ---------------------------------------------------------------------------
# 3) 组装 .app
# ---------------------------------------------------------------------------
step "组装 $APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" \
         "$APP/Contents/Resources" \
         "$APP/Contents/Library/PrivilegedHelperTools" \
         "$APP/Contents/Library/LaunchDaemons"

cp "$BIN_DIR/Banlance" "$APP/Contents/MacOS/Banlance"
cp "$BIN_DIR/banlanced" "$APP/Contents/Library/PrivilegedHelperTools/com.banlance.helper"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
# 本地化资源（en.lproj / zh-Hans.lproj）：SwiftUI 的 Text/Button 文案按系统或手动语言自动取词
if [ -d "$ROOT/Resources/en.lproj" ]; then
    mkdir -p "$APP/Contents/Resources/en.lproj"
    cp "$ROOT/Resources/en.lproj/Localizable.strings" "$APP/Contents/Resources/en.lproj/Localizable.strings"
fi
cp "$ROOT/Resources/com.banlance.helper.plist" "$APP/Contents/Library/LaunchDaemons/com.banlance.helper.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# 安装/卸载脚本与许可/说明文档随包附带（App 内「关于」页据此展示并调用）
cp "$ROOT/scripts/install-helper.sh" "$APP/Contents/Resources/install-helper.sh"
cp "$ROOT/scripts/uninstall-helper.sh" "$APP/Contents/Resources/uninstall-helper.sh"
cp "$ROOT/scripts/diagnose-helper.sh" "$APP/Contents/Resources/diagnose-helper.sh" 2>/dev/null || true
cp "$ROOT/scripts/support-report.sh" "$APP/Contents/Resources/support-report.sh" 2>/dev/null || true
chmod 755 "$APP/Contents/Resources/"*.sh
for doc in LICENSE THIRD_PARTY_NOTICES.md; do
    if [ -f "$ROOT/$doc" ]; then cp "$ROOT/$doc" "$APP/Contents/Resources/$doc"; fi
done

# ---------------------------------------------------------------------------
# 4) ad-hoc 代码签名（先签嵌套 Helper，再签整个 .app）
# ---------------------------------------------------------------------------
step "ad-hoc 代码签名"
codesign --force --sign - --identifier com.banlance.helper --timestamp=none "$APP/Contents/Library/PrivilegedHelperTools/com.banlance.helper"
codesign --force --sign - --identifier com.banlance.app --timestamp=none "$APP"
codesign --verify --deep --strict --verbose=2 "$APP" 2>&1 | sed 's/^/    /'

# ---------------------------------------------------------------------------
# 5) 打包 ZIP 与 DMG
# ---------------------------------------------------------------------------
step "打包 ZIP 与 DMG"
ZIP="$DIST/Banlance-$VERSION-macOS.zip"
DMG="$DIST/Banlance-$VERSION-macOS.dmg"
rm -f "$ZIP" "$DMG"
ditto -c -k --keepParent "$APP" "$ZIP"

STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
mkdir -p "$STAGE/使用前必读"
cp "$ROOT/LICENSE" "$STAGE/使用前必读/" 2>/dev/null || true
cp "$ROOT/THIRD_PARTY_NOTICES.md" "$STAGE/使用前必读/" 2>/dev/null || true
hdiutil create -volname "衡 Banlance $VERSION" -srcfolder "$STAGE" -ov -format UDZO -quiet "$DMG"
rm -rf "$STAGE"

step "发版断言"
EXPECT_ARCH="universal"
[ -n "$ARCH" ] && EXPECT_ARCH="$ARCH"
sh "$ROOT/scripts/check-release.sh" "$DIST" "$EXPECT_ARCH" || { printf '\033[31m发版断言未通过，已中止\033[0m\n'; exit 1; }

step "完成"
echo "应用：$APP"
echo "压缩包：$ZIP"
echo "安装镜像：$DMG"
echo "架构：$(lipo -archs "$APP/Contents/MacOS/Banlance")"
echo "签名：$(codesign -dv "$APP" 2>&1 | grep -E 'Identifier|Signature' | tr '\n' ' ')"
