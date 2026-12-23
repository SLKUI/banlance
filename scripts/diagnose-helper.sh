#!/bin/sh
# diagnose-helper.sh —— 只读诊断：Helper 装不上 / 装完离线时收集证据
# 用法：sh scripts/diagnose-helper.sh          （无需 root）
#       sh scripts/diagnose-helper.sh > helper-report.txt
# 不会修改任何文件，也不会请求管理员权限。
set -u
LABEL="com.banlance.helper"
DST_HELPER="/Library/PrivilegedHelperTools/$LABEL"
DST_LAUNCHER="$DST_HELPER.launcher"
DST_PLIST="/Library/LaunchDaemons/$LABEL.plist"
DIR="/Library/Application Support/Banlance"

echo "===== 衡 Banlance · Helper 诊断 ====="
date
echo
echo "--- 1. 系统 ---"
echo "macOS:  $(sw_vers -productVersion 2>/dev/null) ($(sw_vers -buildVersion 2>/dev/null))"
echo "arch:   $(uname -m)"
echo "Apple Silicon: $(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)"
echo "model:  $(sysctl -n hw.model 2>/dev/null)"
echo "Rosetta: $( [ -d /Library/Apple/usr/libexec/oah ] && echo 已安装 || echo 未安装 )"
echo
echo "--- 2. 安装包内的 Helper（App 侧） ---"
for app in /Applications/Banlance.app "$HOME/Applications/Banlance.app"; do
    H="$app/Contents/Library/PrivilegedHelperTools/$LABEL"
    if [ -f "$H" ]; then
        echo "路径: $app"
        echo "架构: $(/usr/bin/file -b "$H" 2>/dev/null | /usr/bin/head -1)"
        /usr/bin/codesign -dv "$H" 2>&1 | sed 's/^/  /'
        /usr/bin/codesign --verify --strict "$H" 2>&1 | sed 's/^/  verify: /'
    fi
done
echo
echo "--- 3. 已安装的 Helper ---"
if [ -f "$DST_HELPER" ]; then
    echo "路径: $DST_HELPER"
    ls -l "$DST_HELPER"
    echo "架构: $(/usr/bin/file -b "$DST_HELPER" 2>/dev/null | /usr/bin/head -1)"
    /usr/bin/codesign -dv "$DST_HELPER" 2>&1 | sed 's/^/  /'
    /usr/bin/codesign --verify --strict "$DST_HELPER" 2>&1 | sed 's/^/  verify: /'
else
    echo "未安装"
fi
[ -f "$DST_LAUNCHER" ] && echo "启动器存在：${DST_LAUNCHER}（说明用的是 /bin/sh 启动方式）"
echo
echo "--- 4. launchd 注册状态 ---"
if [ -f "$DST_PLIST" ]; then
    ls -l "$DST_PLIST"
    /usr/libexec/PlistBuddy -c "Print :Program" "$DST_PLIST" 2>&1 | sed 's/^/  Program: /'
else
    echo "plist 不存在"
fi
echo "launchctl print："
launchctl print system/"$LABEL" 2>&1 | head -25 | sed 's/^/  /'
echo
echo "--- 5. 套接字与令牌 ---"
[ -S /var/run/banlance.sock ] && echo "socket: 存在" || echo "socket: 缺失"
[ -f "$DIR/token" ] && echo "token:  存在" || echo "token:  缺失"
echo
echo "--- 6. helper.log 末尾 30 行 ---"
tail -30 "$DIR/helper.log" 2>/dev/null || echo "（读不到日志，可能需要 sudo）"
echo
echo "--- 7. 最近与本 App 相关的崩溃报告 ---"
ls -t "$HOME/Library/Logs/DiagnosticReports" 2>/dev/null | grep -iE "banlance" | head -5
ls -t /Library/Logs/DiagnosticReports 2>/dev/null | grep -iE "banlance" | head -5
echo
echo "===== 结束：把以上内容整段贴回 Issue 即可 ====="
