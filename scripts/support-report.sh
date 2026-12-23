#!/bin/sh
# support-report.sh —— 生成一份「机型支持矩阵」可回填的记录
#
# 用法（不需要管理员权限）：
#   sh /Applications/Banlance.app/Contents/Resources/support-report.sh
#   sh scripts/support-report.sh > ~/Desktop/support-report.txt
#
# 输出两部分：
#   1) 一段可直接粘进 docs/SUPPORT_MATRIX.md 的 Markdown 表格行
#   2) 供排查用的详细事实（芯片、SMC 键、电池、风扇、签名）
# 只读采集，不上传任何内容，不含序列号。
set -u

MODEL="$(sysctl -n hw.model 2>/dev/null || echo unknown)"
CHIP="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo unknown)"
IS_AS="$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)"
[ "$IS_AS" = "1" ] && CHIP="Apple Silicon（$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo arm64)）"
OSV="$(sw_vers -productVersion 2>/dev/null || echo unknown)"
OSB="$(sw_vers -buildVersion 2>/dev/null || echo unknown)"
CORE="$(sysctl -n hw.ncpu 2>/dev/null || echo '?')"

# SMC 是否存在：有 SMC 才可能控制充电/风扇
if ioreg -l 2>/dev/null | grep -qi "AppleSMC"; then SMC="有"; else SMC="无"; fi
# 电池
if pmset -g batt 2>/dev/null | grep -q "InternalBattery"; then BATT="有"; else BATT="无"; fi
# 风扇：SMC 键枚举需要 banlance-probe，这里只做保守表述，避免误判
FAN="未探测（用 banlance-probe --fans 确认）"
# App 与 Helper 架构
APP="/Applications/Banlance.app"
HELPER="$APP/Contents/Library/PrivilegedHelperTools/com.banlance.helper"
APP_ARCH="$(/usr/bin/file -b "$APP/Contents/MacOS/Banlance" 2>/dev/null | /usr/bin/head -1 || echo '未安装')"
HELPER_ARCH="$(/usr/bin/file -b "$HELPER" 2>/dev/null | /usr/bin/head -1 || echo '未找到')"
HELPER_SIG="$(/usr/bin/codesign -dv "$HELPER" 2>/dev/null | sed -n 's/^Signature=//p' || true)"
if [ ! -f "$HELPER" ]; then
    HELPER_SIG="未安装"
elif [ -z "$HELPER_SIG" ]; then
    HELPER_SIG="无签名（Apple Silicon 上将无法执行，需重装 Helper）"
fi
HELPER_VER="$(defaults read "$APP/Contents/Info" CFBundleShortVersionString 2>/dev/null || echo '?')"

echo "===== 粘到 docs/SUPPORT_MATRIX.md 的表格行 ====="
printf '| %s（%s） | macOS %s | App `%s` / Helper `%s`，签名 %s | 待补充 | 用户上报（%s） |\n' \
    "$MODEL" "${CHIP}" "$OSV" "$APP_ARCH" "$HELPER_ARCH" "$HELPER_SIG" "$(date +%Y-%m-%d)"
echo
echo "===== 详细事实 ====="
echo "机型        : $MODEL"
echo "芯片        : $CHIP"
echo "Apple Silicon: $IS_AS"
echo "系统        : macOS $OSV ($OSB)"
echo "核心数      : $CORE"
echo "SMC         : $SMC"
echo "电池        : $BATT"
echo "风扇        : $FAN"
echo "App 版本    : $HELPER_VER"
echo "App 架构    : $APP_ARCH"
echo "Helper 架构 : $HELPER_ARCH"
echo "Helper 签名 : $HELPER_SIG"
echo
echo "===== 充电相关键（经 banlance-probe，若已构建） ====="
for p in "$PWD/.build/release/banlance-probe" "$HOME/banlance/.build/release/banlance-probe"; do
    if [ -x "$p" ]; then
        echo "# $p"
        "$p" --charge 2>&1 | head -20
        break
    fi
done
echo "（没有 banlance-probe 时以上为空；请到后台「电池 → 能力探测」页面截图替代）"
echo
echo "===== 提示 ====="
echo "把第一段那行贴到 issue 或 PR，即可把你这台机器补进支持矩阵。"
