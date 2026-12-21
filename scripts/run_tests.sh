#!/bin/sh
# run_tests.sh —— 运行 BanlanceKit 单元测试
# 本机只安装了 Command Line Tools（没有 Xcode.app）时，Swift Testing 框架位于 CLT 目录内，
# 需要显式提供 Framework 搜索路径与运行时 rpath；装有完整 Xcode 的机器直接 `swift test` 即可。
set -eu
cd "$(dirname "$0")/.."

CLT_FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
CLT_LIB="/Library/Developer/CommandLineTools/Library/Developer/usr/lib"

if [ -d "$CLT_FRAMEWORKS/Testing.framework" ] && [ ! -d "/Applications/Xcode.app" ]; then
    exec swift test \
        -Xswiftc "-F$CLT_FRAMEWORKS" \
        -Xlinker -F"$CLT_FRAMEWORKS" \
        -Xlinker -rpath -Xlinker "$CLT_FRAMEWORKS" \
        -Xlinker -rpath -Xlinker "$CLT_LIB" "$@"
else
    exec swift test "$@"
fi
