#!/bin/sh
# uninstall-helper.sh —— 恢复系统默认并卸载特权 Helper（以 root 运行）
# 由 App 通过管理员授权调用；也可手动：sudo /bin/sh scripts/uninstall-helper.sh（打包版位于 Banlance.app/Contents/Resources/）
set -u
DIR="/Library/Application Support/Banlance"

if [ "$(id -u)" != "0" ]; then
    echo "需要管理员权限（root）"
    exit 1
fi

# 1) 先请求运行中的 Helper 恢复系统默认（风扇自动、充电上限 100%）
TOKEN=""
if [ -f "$DIR/token" ]; then
    TOKEN=$(tr -d '\r\n ' < "$DIR/token")
fi
if [ -S /var/run/banlance.sock ] && [ -n "$TOKEN" ]; then
    if command -v nc >/dev/null 2>&1; then
        printf '{"token":"%s","command":"restoreAll"}\n' "$TOKEN" | nc -U -w 3 /var/run/banlance.sock >/dev/null 2>&1 || true
    fi
    sleep 1
fi

# 2) 停止服务；Helper 的 SIGTERM 处理器会再次执行恢复默认后退出
launchctl bootout system/com.banlance.helper >/dev/null 2>&1 || true
# 安装脚本的最后兜底会用 `launchctl submit` 临时注册，这里一并清掉
launchctl remove com.banlance.helper >/dev/null 2>&1 || true
i=0
while launchctl print system/com.banlance.helper >/dev/null 2>&1 && [ "$i" -lt 12 ]; do
    sleep 0.5
    i=$((i + 1))
done
pkill -f "PrivilegedHelperTools/com.banlance.helper" >/dev/null 2>&1 || true
sleep 0.5

# 3) 删除文件（含 /bin/sh 启动器与 plist 备份）
# 用 rm -rf：残留的同名目录/符号链接会让 rm -f 静默失败，随后重装时 install 把文件拷进目录，
# lipo 读到目录 → 报「实际架构：unknown」
rm -f /Library/LaunchDaemons/com.banlance.helper.plist
rm -rf /Library/PrivilegedHelperTools/com.banlance.helper
rm -rf /Library/PrivilegedHelperTools/com.banlance.helper.launcher
rm -f /var/run/banlance.sock /var/run/banlance.lock
rm -rf "$DIR"

echo "已卸载 Helper：风扇恢复系统自动，充电上限恢复 100%"
exit 0
