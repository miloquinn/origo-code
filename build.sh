#!/usr/bin/env bash
set -euo pipefail

# HarmonyOS 项目构建脚本 (macOS)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/env.sh"

if [[ $# -eq 0 ]]; then
  set -- --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
fi

"$DEVECO_HOME/tools/hvigor/bin/hvigorw" "$@"
