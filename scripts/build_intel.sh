#!/bin/sh
# build_intel.sh —— 构建「衡 Banlance」Intel x86_64 版本（等价于 sh scripts/build_app.sh --arch x86_64）
set -eu
exec sh "$(dirname "$0")/build_app.sh" --arch x86_64 "$@"
