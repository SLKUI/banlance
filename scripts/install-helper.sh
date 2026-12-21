#!/bin/sh
# install-helper.sh —— 安装并启动特权 Helper（以 root 运行）
# 由 App 通过 `osascript -e 'do shell script "..." with administrator privileges'` 调用：install-helper.sh <Banlance.app 路径>
set -u

ADMIN_GID=$(dscl . -read /Groups/admin PrimaryGroupID 2>/dev/null | awk '{print $2}')
[ -n "${ADMIN_GID:-}" ] || ADMIN_GID=80

DIR="/Library/Application Support/Banlance"
DST_HELPER="/Library/PrivilegedHelperTools/com.banlance.helper"
DST_PLIST="/Library/LaunchDaemons/com.banlance.helper.plist"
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
if [ -z "$SRC_ARG" ] || [ ! -f "$SRC_HELPER" ]; then
    echo "安装包缺少 Helper 二进制：$SRC_HELPER"
    exit 1
fi
if [ ! -f "$SRC_PLIST" ]; then
    echo "安装包缺少 launchd 配置文件：$SRC_PLIST"
    exit 1
fi

# 1) 停掉旧服务：旧 Helper 收到 SIGTERM 会先恢复硬件默认（风扇自动、充电 100%）
launchctl bootout system/com.banlance.helper >/dev/null 2>&1 || true
sleep 0.5

# 2) 安装文件（纠正权限与属主）
install -d -o root -g wheel -m 0755 /Library/PrivilegedHelperTools
install -d -o root -g wheel -m 0755 /Library/LaunchDaemons
install -d -o root -g "$ADMIN_GID" -m 0750 "$DIR"
install -o root -g wheel -m 0755 "$SRC_HELPER" "$DST_HELPER"
xattr -cr "$DST_HELPER" 2>/dev/null || true
# macOS 26 的 launchd 会拒绝加载带 ad-hoc 签名（未公证）的守护进程：bootstrap 返回 EIO(5)。
# Helper 由 launchd 以 root 启动，签名不是必需的，去掉签名即可稳定加载（实测有效）。
codesign --remove-signature "$DST_HELPER" >/dev/null 2>&1 || true
install -o root -g wheel -m 0644 "$SRC_PLIST" "$DST_PLIST"
rm -f /var/run/banlance.sock /var/run/banlance.lock

# 3) 启动服务（四级兜底：bootstrap → submit → load -w，任意一级成功即可）
# 注意：macOS 26 上 bootstrap 可能返回 0 但服务未真正注册，因此以 `launchctl print` 为准，最多重试 3 次
STARTED=0
n=0
while [ "$n" -lt 3 ]; do
    launchctl bootstrap system "$DST_PLIST" >/dev/null 2>&1 || true
    sleep 1
    if launchctl print system/com.banlance.helper >/dev/null 2>&1; then
        STARTED=1
        break
    fi
    n=$((n + 1))
done
launchctl enable system/com.banlance.helper >/dev/null 2>&1 || true
if [ "$STARTED" = "1" ]; then
    launchctl kickstart -k system/com.banlance.helper >/dev/null 2>&1 || true
fi
if [ "$STARTED" = "0" ]; then
    # 旧式接口（部分系统版本对 ad-hoc/未签名 Helper 更宽容）
    if launchctl load -w "$DST_PLIST" >/dev/null 2>&1; then STARTED=1; fi
fi
if [ "$STARTED" = "0" ]; then
    if launchctl submit -l com.banlance.helper -- "$DST_HELPER" >/dev/null 2>&1; then STARTED=1; fi
fi
if [ "$STARTED" = "0" ]; then
    echo "launchctl 启动失败（bootstrap/load/submit 均失败），请查看 $DIR/helper.log"
    exit 2
fi

# 4) 等待套接字与令牌就绪（最多 15 秒）
i=0
while [ "$i" -lt 30 ]; do
    if [ -S /var/run/banlance.sock ] && [ -f "$DIR/token" ]; then
        break
    fi
    sleep 0.5
    i=$((i + 1))
done

if [ ! -S /var/run/banlance.sock ] || [ ! -f "$DIR/token" ]; then
    echo "Helper 未在 15 秒内就绪。请检查 $DIR/helper.log（可执行：sudo launchctl print system/com.banlance.helper）"
    exit 3
fi

echo "Helper 已安装并启动（PID $(launchctl print system/com.banlance.helper 2>/dev/null | awk '/^\tpid = /{print $3; exit}')）"
exit 0
