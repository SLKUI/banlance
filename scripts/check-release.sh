#!/bin/sh
# check-release.sh —— 发版前断言：挡住「Intel 上绿、Apple Silicon 上炸」这类回归
#
# 用法：sh scripts/check-release.sh [dist 目录] [期望架构：universal|x86_64|arm64，默认 universal]
# 退出码：0 全部通过；1 有断言失败（构建脚本会因此中止）
#
# 检查项（每一项目前都对应过一次真实事故或真实风险）：
#   1. .app 与 Helper 都是 universal（x86_64 + arm64）—— arm64 缺切片 = M 芯片装不上
#   2. Helper 必须带有效代码签名 —— 「code object is not signed at all」在 arm64 上等于无法执行
#   3. Helper 签名能被 --strict 校验 —— lipo/替换/压缩后签名失效的常见形态
#   4. .app 整体签名有效
#   5. 包内 install-helper.sh 是含架构分流的新版（Apple Silicon 不删签名）
#   6. 包内 diagnose-helper.sh 存在（用户报障时要能直接跑）
#   7. Info.plist 版本号与构建脚本 VERSION 一致
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="${1:-$ROOT/dist}"
EXPECT="${2:-universal}"
case "$EXPECT" in
    universal)        NEEDS="x86_64 arm64" ;;
    x86_64|arm64)     NEEDS="$EXPECT" ;;
    *)                NEEDS="x86_64 arm64" ;;
esac
APP="$DIST/Banlance.app"
HELPER_REL="Contents/Library/PrivilegedHelperTools/com.banlance.helper"
HELPER="$APP/$HELPER_REL"
APP_BIN="$APP/Contents/MacOS/Banlance"

FAIL=0
ok()   { printf '  \033[32m✓\033[0m %s\n' "$1"; }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$1"; FAIL=$((FAIL + 1)); }
info() { printf '  · %s\n' "$1"; }

echo "==> 发版断言：$APP"

# 0) 产物存在
[ -d "$APP" ] || { bad "找不到 ${APP}（先跑构建脚本）"; exit 1; }
[ -f "$HELPER" ] || { bad "包里缺 Helper：$HELPER_REL"; exit 1; }
[ -f "$APP_BIN" ] || { bad "包里缺主程序"; exit 1; }

# 1) 架构
ARCHS_APP="$(/usr/bin/lipo -archs "$APP_BIN" 2>/dev/null || echo unknown)"
ARCHS_HELPER="$(/usr/bin/lipo -archs "$HELPER" 2>/dev/null || echo unknown)"
for need in $NEEDS; do
    case "$ARCHS_APP" in *"$need"*) : ;; *) bad "主程序缺 $need 切片（实际：${ARCHS_APP}）";; esac
    case "$ARCHS_HELPER" in *"$need"*) : ;; *) bad "Helper 缺 $need 切片（实际：${ARCHS_HELPER}）";; esac
done
ok "架构（期望 ${EXPECT}）：主程序 [$ARCHS_APP] / Helper [$ARCHS_HELPER]"

# 2) 签名存在性（这是 Apple Silicon 上「装不上」的第一成因）
SIG_LINE="$(/usr/bin/codesign -dv "$HELPER" 2>&1 | grep -E '^Signature' || true)"
if [ -z "$SIG_LINE" ]; then
    bad "Helper 没有代码签名（arm64 上会被内核直接拒绝执行）"
else
    ok "Helper 签名存在：$SIG_LINE"
fi

# 3) 签名有效性
if /usr/bin/codesign --verify --strict "$HELPER" >/dev/null 2>&1; then
    ok "Helper 签名 --strict 校验通过"
else
    bad "Helper 签名校验失败：$(/usr/bin/codesign --verify --strict "$HELPER" 2>&1 | tail -1)"
fi

# 4) App 整体签名
if /usr/bin/codesign --verify --deep --strict "$APP" >/dev/null 2>&1; then
    ok "App 整体签名校验通过"
else
    bad "App 签名校验失败：$(/usr/bin/codesign --verify --deep --strict "$APP" 2>&1 | tail -1)"
fi

# 5) 包内安装脚本是新版（含架构分流）
IH="$APP/Contents/Resources/install-helper.sh"
if [ -f "$IH" ] && grep -q "IS_APPLE_SILICON" "$IH" 2>/dev/null; then
    ok "包内 install-helper.sh 为架构分流版本"
else
    bad "包内 install-helper.sh 不是新版（缺 IS_APPLE_SILICON 架构分流）"
fi
# 旧版是无条件 remove-signature，新版只能出现在 Intel 分支里
if [ -f "$IH" ] && grep -q 'IS_APPLE_SILICON" = "0"' "$IH" 2>/dev/null; then
    ok "remove-signature 已收敛到 Intel 分支"
else
    info "提示：未检测到 Intel 分支的 remove-signature（若已彻底移除可忽略）"
fi

# 6) 诊断脚本随包
if [ -f "$APP/Contents/Resources/diagnose-helper.sh" ] && [ -f "$APP/Contents/Resources/support-report.sh" ]; then
    ok "包内含 diagnose-helper.sh 与 support-report.sh"
else
    bad "包内缺 diagnose-helper.sh 或 support-report.sh（用户报障与回填矩阵时需要）"
fi

# 7) 版本号一致
V_SCRIPT="$(grep -m1 '^VERSION=' "$ROOT/scripts/build_app.sh" 2>/dev/null | cut -d'"' -f2 || true)"
V_PLIST="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" 2>/dev/null || echo '')"
if [ -n "$V_SCRIPT" ] && [ "$V_SCRIPT" = "$V_PLIST" ]; then
    ok "版本号一致：$V_PLIST"
else
    bad "版本号不一致：构建脚本 [$V_SCRIPT] vs 包内 [$V_PLIST]"
fi

# 摘要
echo
if [ "$FAIL" -eq 0 ]; then
    printf '\033[32m全部断言通过\033[0m —— 可以发布\n'
    exit 0
fi
printf '\033[31m%d 项断言失败，禁止发布\033[0m\n' "$FAIL"
exit 1
