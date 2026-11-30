#!/usr/bin/env bash
# 実行中のプラットフォームを macos / wsl / linux のいずれかで出力する。
# WSL は Linux の一種だが、Windows ホスト連携 (クリップボード等) が必要なため別扱いにする
set -euo pipefail

case "$(uname -s)" in
  Darwin)
    echo macos
    ;;
  Linux)
    if [ -n "${WSL_DISTRO_NAME:-}" ] || grep -qi microsoft /proc/version 2>/dev/null; then
      echo wsl
    else
      echo linux
    fi
    ;;
  *)
    echo "未対応の OS です: $(uname -s)" >&2
    exit 1
    ;;
esac
