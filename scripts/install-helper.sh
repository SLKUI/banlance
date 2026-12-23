#!/bin/sh
# install-helper.sh —— 安装并启动特权 Helper（以 root 运行）
# 由 App 通过 `osascript -e 'do shell script "..." with administrator privileges'` 调用：install-helper.sh <暂存目录|Banlance.app 路径>
#
# Apple Silicon 与 Intel 的差异（v3.0.5 修复）：
#   Apple Silicon 内核强制要求所有可执行文件带有效代码签名，未签名的 arm64 二进制会被直接 SIGKILL；
#   launchd 拉不起来、套接字不出现，表现就是「Helper 装不上、装完一直离线」。
#   旧版为了绕开 macOS 26 launchd 对 ad-hoc 守护进程的 EIO(5) 拒绝，统一执行 codesign --remove-signature，
#   在 Intel 上没事，在 M 芯片上是致命的。现在按架构分流，并新增「/bin/sh 启动器」一层：
#   launchd 校验的是平台签名的 /bin/sh，Helper 由 sh exec 起来，签名得以保留。
set -u

ADMIN_GID=$(dscl . -read /Groups/admin PrimaryGroupID 2>/dev/null | awk '{print $2}')
[ -n "${ADMIN_GID:-}" ] || ADMIN_GID=80

DIR="/Library/Application Support/Banlance"
DST_HELPER="/Library/PrivilegedHelperTools/com.banlance.helper"
DST_LAUNCHER="/Library/PrivilegedHelperTools/com.banlance.helper.launcher"
DST_PLIST="/Library/LaunchDaemons/com.banlance.helper.plist"
LABEL="com.banlance.helper"

# 入参可以是：① App 暂存目录（含 com.banlance.helper / com.banlance.helper.plist）
#             ② 已打包的 .app 路径（旧用法）
SRC_ARG="${1:-}"
if [ -n "$SRC_ARG" ] && [ -f "$SRC_ARG/com.banlance.helper" ]; then
    SRC_HELPER="$SRC_ARG/com.banlance.helper"
    SRC_PLIST="$SRC_ARG/com.banlance.helper.plist"
else
    SRC_HELPER="${SRC_ARG}/Contents/Library/PrivilegedHelperTools/com.banlance.helper"
    SRC_PLIST="${SRC_ARG}/Contents/Library/LaunchDaemons/com.banlance.helper.plist"
fi

if [ "$(id -u)" != "0" ]; then
    echo "需要管理员权限（root）"
    exit 1
fi
APP_VER="unknown"
for _plist in "$SRC_ARG/Info.plist" "$SRC_ARG/Contents/Info.plist"; do
    if [ -f "$_plist" ]; then
        APP_VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$_plist" 2>/dev/null || echo unknown)"
        break
    fi
done
if [ -z "$SRC_ARG" ] || [ ! -f "$SRC_HELPER" ]; then
    echo "安装包缺少 Helper 二进制：${SRC_HELPER}"
    echo "来源：${SRC_ARG:-（空）}（App 版本 ${APP_VER}）"
    echo "这通常意味着 App 不完整（解压丢失或被清理工具删过）。请重新下载 universal 的 dmg，把 App 拖进「应用程序」后再试。"
    exit 1
fi
SRC_SIZE="$(/usr/bin/stat -f%z "$SRC_HELPER" 2>/dev/null || echo 0)"
if [ "$SRC_SIZE" -lt 100000 ]; then
    echo "包内 Helper 只有 ${SRC_SIZE} 字节，明显不完整：${SRC_HELPER}"
    echo "来源：${SRC_ARG}（App 版本 ${APP_VER}）"
    echo "请重新下载 universal 的 dmg 覆盖安装后再试。"
    exit 4
fi
echo "安装来源：${SRC_ARG}（App 版本 ${APP_VER}）"
if [ ! -f "$SRC_PLIST" ]; then
    echo "安装包缺少 launchd 配置文件：$SRC_PLIST"
    exit 1
fi

IS_APPLE_SILICON=0
[ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = "1" ] && IS_APPLE_SILICON=1

# 1) 停掉旧服务：旧 Helper 收到 SIGTERM 会先恢复硬件默认（风扇自动、充电 100%）
launchctl bootout system/"$LABEL" >/dev/null 2>&1 || true
launchctl remove "$LABEL" >/dev/null 2>&1 || true
sleep 0.5

# 2) 安装文件（纠正权限与属主）
install -d -o root -g wheel -m 0755 /Library/PrivilegedHelperTools
install -d -o root -g wheel -m 0755 /Library/LaunchDaemons
install -d -o root -g "$ADMIN_GID" -m 0750 "$DIR"
# 目标位置若残留同名目录 / 符号链接（旧版本或手工清理留下的），install 会把文件拷进目录内部，
# 随后 lipo 读到的是目录 → 报「实际架构：unknown」。先清掉这类残留。
for _p in "$DST_HELPER" "$DST_PLIST"; do
    if [ -e "$_p" ] && [ ! -f "$_p" ]; then
        echo "清理目标位置的残留（不是普通文件）：$_p"
        rm -rf "$_p"
    fi
done
install -o root -g wheel -m 0755 "$SRC_HELPER" "$DST_HELPER"
install -o root -g wheel -m 0644 "$SRC_PLIST" "$DST_PLIST"
if [ ! -f "$DST_HELPER" ]; then
    echo "安装后目标不是普通文件：$DST_HELPER（file：$(/usr/bin/file "$DST_HELPER" 2>&1 | head -1)）"
    exit 4
fi
xattr -cr "$DST_HELPER" 2>/dev/null || true
rm -f /var/run/banlance.sock /var/run/banlance.lock "$DST_LAUNCHER"

# 3) 架构校验：Apple Silicon 上不能依赖纯 Intel 版 Helper（那要靠 Rosetta，不能默认假设存在）
# 注意：/usr/bin/lipo 由 Xcode 命令行工具提供，用户机器上很可能没有（未装 CLT 时直接失败），
# 不能作为判定依据。/usr/bin/file 是系统自带的，一定能用。
ARCH_DESC="$(/usr/bin/file -b "$DST_HELPER" 2>/dev/null | /usr/bin/head -1)"
if [ -z "$ARCH_DESC" ]; then
    ARCH_DESC="$(/usr/bin/lipo -archs "$DST_HELPER" 2>/dev/null | /usr/bin/head -1)" || ARCH_DESC=""
fi
[ -z "$ARCH_DESC" ] && ARCH_DESC="unknown"
ARCHS="$ARCH_DESC"
HAS_ARM64=0
case "$ARCH_DESC" in *arm64*) HAS_ARM64=1 ;; esac
if [ "$IS_APPLE_SILICON" = "1" ]; then
    case "$HAS_ARM64" in
        1) : ;;
        *)
            if [ "$ARCHS" = "unknown" ]; then
                echo "无法识别已安装 Helper 的架构（file 与 lipo 都读不出来），已收集证据："
                echo "  来源 App：${SRC_ARG}（版本 ${APP_VER}）"
                echo "  源文件：${SRC_HELPER}（${SRC_SIZE} 字节）"
                echo "  已安装：${DST_HELPER}"
                echo "  file：$(/usr/bin/file "$DST_HELPER" 2>&1 | head -1)"
                echo "建议：重新下载 universal 的 dmg，把 App 拖进「应用程序」替换后再试一次；若仍失败，请把以上几行和设置页截图一起发回。"
                exit 4
            fi
            echo "此安装包不含 arm64 Helper（实际架构：${ARCHS}）。Apple Silicon 上必须使用 universal 安装包，请到 Releases 下载 universal 版后重试。"
            exit 4
            ;;
    esac
fi

# 4) 代码签名：目标是「保证有效」，不再「一律去掉」
#    Apple Silicon：未签名 = 无法执行，任何情况下都不做 remove-signature。
#    Intel：未签名可以跑，所以保留旧版兜底（见下方 C 分支）。
verify_sig() { /usr/bin/codesign --verify --strict "$DST_HELPER" >/dev/null 2>&1; }
SIG_STATE="有效"
if ! verify_sig; then
    /usr/bin/codesign --force --sign - --identifier "$LABEL" --timestamp=none "$DST_HELPER" >/dev/null 2>&1 || true
    if verify_sig; then
        SIG_STATE="已重新 ad-hoc 签名"
    else
        SIG_STATE="无效"
    fi
fi
if [ "$SIG_STATE" = "无效" ] && [ "$IS_APPLE_SILICON" = "1" ]; then
    echo "Helper 代码签名无效且无法重建（Apple Silicon 不允许执行未签名二进制）：$(/usr/bin/codesign --verify --strict "$DST_HELPER" 2>&1 | tail -2)"
    exit 5
fi

# 5) 启动服务：分级尝试，以「套接字 + 令牌就绪」为唯一成功判据
wait_ready() {
    _limit="${1:-20}"
    _i=0
    while [ "$_i" -lt "$_limit" ]; do
        if [ -S /var/run/banlance.sock ] && [ -f "$DIR/token" ]; then return 0; fi
        sleep 0.5
        _i=$((_i + 1))
    done
    return 1
}
stop_service() {
    launchctl bootout system/"$LABEL" >/dev/null 2>&1 || true
    launchctl remove "$LABEL" >/dev/null 2>&1 || true
    sleep 1
}

STARTED=0
MODE=""

# A) 直接以 Helper 作为 Program
n=0
while [ "$n" -lt 2 ] && [ "$STARTED" = "0" ]; do
    launchctl bootstrap system "$DST_PLIST" >/dev/null 2>&1 || true
    if wait_ready 16; then STARTED=1; MODE="direct"; fi
    n=$((n + 1))
    [ "$STARTED" = "0" ] && stop_service
done

# B) /bin/sh 启动器：launchd 校验平台签名的 /bin/sh，Helper 由 sh exec，签名得以保留
if [ "$STARTED" = "0" ]; then
    printf '#!/bin/sh\nexec "%s"\n' "$DST_HELPER" > "$DST_LAUNCHER"
    chmod 0755 "$DST_LAUNCHER"
    chown root:wheel "$DST_LAUNCHER"
    /usr/libexec/PlistBuddy -c "Set :Program $DST_LAUNCHER" "$DST_PLIST" >/dev/null 2>&1 || true
    launchctl bootstrap system "$DST_PLIST" >/dev/null 2>&1 || true
    if wait_ready 16; then
        STARTED=1
        MODE="launcher"
    else
        stop_service
        install -o root -g wheel -m 0644 "$SRC_PLIST" "$DST_PLIST"
        rm -f "$DST_LAUNCHER"
    fi
fi

# C) 仅 Intel：去掉签名再试（旧版实测有效的兜底；Apple Silicon 绝不能走这条路）
if [ "$STARTED" = "0" ] && [ "$IS_APPLE_SILICON" = "0" ]; then
    /usr/bin/codesign --remove-signature "$DST_HELPER" >/dev/null 2>&1 || true
    launchctl bootstrap system "$DST_PLIST" >/dev/null 2>&1 || true
    if wait_ready 16; then STARTED=1; MODE="unsigned"; fi
    [ "$STARTED" = "0" ] && stop_service
fi

# D) 旧式接口（临时注册，不写 plist；重启后失效，仅作最后兜底）
if [ "$STARTED" = "0" ]; then
    if launchctl submit -l "$LABEL" -- "$DST_HELPER" >/dev/null 2>&1 && wait_ready 20; then
        STARTED=1
        MODE="submit"
    fi
fi

if [ "$STARTED" = "0" ]; then
    echo "launchctl 启动失败（direct / launcher / legacy / submit 都没能就绪）。"
    echo "架构：${ARCHS}；Apple Silicon：${IS_APPLE_SILICON}；签名：$SIG_STATE"
    echo "--- launchctl print ---"
    launchctl print system/"$LABEL" 2>&1 | head -20
    echo "--- helper.log 末尾 ---"
    tail -20 "$DIR/helper.log" 2>/dev/null || echo "（无日志）"
    exit 2
fi

launchctl enable system/"$LABEL" >/dev/null 2>&1 || true
if [ "$MODE" = "direct" ] || [ "$MODE" = "launcher" ] || [ "$MODE" = "unsigned" ]; then
    launchctl kickstart -k system/"$LABEL" >/dev/null 2>&1 || true
fi

PID=$(launchctl print system/"$LABEL" 2>/dev/null | awk '/^\tpid = /{print $3; exit}')
echo "Helper 已安装并启动（PID ${PID:-?}；启动方式：${MODE}；签名：${SIG_STATE}；架构：${ARCHS}）"
if [ "$MODE" = "submit" ]; then
    echo "注意：当前为临时注册（submit），重启电脑后需要在 App 里重新安装一次。"
fi
exit 0
