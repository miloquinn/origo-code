#!/usr/bin/env bash
# macOS zsh/bash environment setup for origo-code
if [[ -z "${DEVECO_HOME:-}" ]]; then
  for candidate in "/Applications/DevEco-Studio.app/Contents" "/Volumes/Niki/Applications/DevEco-Studio.app/Contents"; do
    if [[ -d "$candidate/sdk" ]]; then
      export DEVECO_HOME="$candidate"
      break
    fi
  done
fi

if [[ -z "${DEVECO_HOME:-}" || ! -d "$DEVECO_HOME/sdk" ]]; then
  echo "DevEco Studio was not found. Set DEVECO_HOME=/Applications/DevEco-Studio.app/Contents" >&2
  return 1 2>/dev/null || exit 1
fi

export DEVECO_SDK_HOME="$DEVECO_HOME/sdk"
export ORIGO_TYPESCRIPT="$DEVECO_SDK_HOME/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript"
export PATH="$DEVECO_HOME/tools/node/bin:$DEVECO_HOME/tools/ohpm/bin:$DEVECO_HOME/tools/hvigor/bin:$DEVECO_SDK_HOME/default/openharmony/toolchains:$PATH"
