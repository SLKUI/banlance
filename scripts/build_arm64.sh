#!/bin/sh
# build_arm64.sh —— 构建「衡 Banlance」Apple Silicon arm64 版本（等价于 sh scripts/build_app.sh --arch arm64）
set -eu
exec sh "$(dirname "$0")/build_app.sh" --arch arm64 "$@"
