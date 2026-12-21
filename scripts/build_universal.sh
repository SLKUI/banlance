#!/bin/sh
# build_universal.sh —— 构建「衡 Banlance」Universal x86_64 + arm64 版本（等价于 sh scripts/build_app.sh --universal）
set -eu
exec sh "$(dirname "$0")/build_app.sh" --universal "$@"
