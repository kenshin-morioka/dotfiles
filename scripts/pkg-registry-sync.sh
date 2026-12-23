#!/usr/bin/env bash
# トークンの露出防止のため、差分の中身は表示しない
set -euo pipefail

dry_run=false
case "${1:-}" in
  "") ;;
  --dry-run) dry_run=true ;;
  *)
    echo "usage: $0 [--dry-run]" >&2
    exit 2
    ;;
esac

root="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
platform=$("$root/scripts/platform.sh")
op_account="${OP_ACCOUNT:-my.1password.com}"

echo "📦 パッケージマネージャのレジストリ設定を同期中...$([ "$dry_run" = false ] || echo ' (dry-run)')"

if ! command -v op >/dev/null 2>&1; then
  echo "  ❌ op (1Password CLI) がないため同期できません" >&2
  exit 1
fi

xdg_config="${XDG_CONFIG_HOME:-$HOME/.config}"

# pnpm 10 系と Bun 1.3+ は macOS でも XDG_CONFIG_HOME が設定されていればそちらを優先する
if [ -n "${XDG_CONFIG_HOME:-}" ]; then
  pnpm_rc="$XDG_CONFIG_HOME/pnpm/rc"
  bunfig="$XDG_CONFIG_HOME/.bunfig.toml"
else
  if [ "$platform" = macos ]; then
    pnpm_rc="$HOME/Library/Preferences/pnpm/rc"
  else
    pnpm_rc="$HOME/.config/pnpm/rc"
  fi
  bunfig="$HOME/.bunfig.toml"
fi

# macOS の pip は XDG_CONFIG_HOME を参照せず、~/Library/Application Support/pip があればそちらを、
# 無ければ ~/.config/pip/pip.conf を読む
if [ "$platform" = macos ]; then
  if [ -d "$HOME/Library/Application Support/pip" ]; then
    pip_conf="$HOME/Library/Application Support/pip/pip.conf"
  else
    pip_conf="$HOME/.config/pip/pip.conf"
  fi
else
  pip_conf="$xdg_config/pip/pip.conf"
fi

template_destinations=(
  "npmrc.tmpl:$HOME/.npmrc"
  "pnpm-rc.tmpl:$pnpm_rc"
  "bunfig.toml.tmpl:$bunfig"
  "uv.toml.tmpl:$xdg_config/uv/uv.toml"
  "pip.conf.tmpl:$pip_conf"
)

umask 077
tmp_dir=$(mktemp -d)
staged=""
trap 'rm -rf "$tmp_dir"; [ -n "$staged" ] && rm -f "$staged"' EXIT

# 1Password の呼び出し (認証・起動コスト) を 1 回で済ませるため、全雛形を 1 ファイルにまとめて op inject に渡す
marker="___PKG_REGISTRY_SYNC_$(od -An -tx1 -N16 /dev/urandom | tr -d ' \n')___:"
bundle_in="$tmp_dir/bundle.tmpl"
bundle_out="$tmp_dir/bundle.out"
: >"$bundle_in"
for entry in "${template_destinations[@]}"; do
  template_name="${entry%%:*}"
  src="$root/pkg-registry/$template_name"
  if [ ! -f "$src" ]; then
    echo "  ❌ 雛形が見つかりません: $src" >&2
    exit 1
  fi
  printf '%s%s\n' "$marker" "$template_name" >>"$bundle_in"
  cat "$src" >>"$bundle_in"
  [ -z "$(tail -c 1 "$src")" ] || printf '\n' >>"$bundle_in"
done

if ! op inject --account "$op_account" -i "$bundle_in" >"$bundle_out"; then
  echo "  ❌ 1Password ($op_account) からの取得に失敗しました。サインイン状態とアイテムを確認してください" >&2
  exit 1
fi

awk -v marker="$marker" -v outdir="$tmp_dir" '
  index($0, marker) == 1 {
    if (out != "") close(out)
    out = outdir "/" substr($0, length(marker) + 1)
    next
  }
  out != "" { print > out }
  END { if (out != "") close(out) }
' "$bundle_out"

failed=0
for entry in "${template_destinations[@]}"; do
  template_name="${entry%%:*}"
  dst="${entry#*:}"
  rendered="$tmp_dir/$template_name"
  if [ ! -f "$rendered" ]; then
    echo "  ❌ $dst の生成結果が見つかりません" >&2
    failed=1
    continue
  fi
  chmod 600 "$rendered"

  if [ -f "$dst" ] && [ ! -L "$dst" ] && cmp -s "$rendered" "$dst"; then
    if [ "$platform" = macos ]; then
      mode=$(stat -f '%Lp' "$dst")
    else
      mode=$(stat -c '%a' "$dst")
    fi
    if [ "$mode" = "600" ]; then
      echo "  ✅ 変更なし: $dst"
      continue
    fi
    if [ "$dry_run" = true ]; then
      echo "  権限変更: $dst ($mode -> 600)"
      continue
    fi
    chmod 600 "$dst"
    echo "  🔒 権限修正: $dst ($mode -> 600)"
    continue
  fi

  action="作成"
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    action="更新"
  fi

  if [ "$dry_run" = true ]; then
    echo "  $action: $dst"
    continue
  fi

  mkdir -p "$(dirname "$dst")"
  # 同一ファイルシステム上でアトミックに差し替えられるよう、出力先と同じディレクトリに一時配置する
  staged=$(mktemp "$(dirname "$dst")/.pkg-registry-sync.XXXXXX")
  chmod 600 "$staged"
  cp "$rendered" "$staged"
  mv -f "$staged" "$dst"
  staged=""
  echo "  ✅ $action: $dst"
done

# pip.conf の uploaded-prior-to = P2D は pip 26.1+ が必要なため、古い pip が入っていれば知らせる
pip_cmd=""
if command -v pip3 >/dev/null 2>&1; then
  pip_cmd="pip3"
elif command -v pip >/dev/null 2>&1; then
  pip_cmd="pip"
fi
if [ -n "$pip_cmd" ]; then
  pip_version=$("$pip_cmd" --version 2>/dev/null | awk '{print $2}' || true)
  if [[ "$pip_version" =~ ^([0-9]+)\.([0-9]+) ]]; then
    if [ "${BASH_REMATCH[1]}" -lt 26 ] || { [ "${BASH_REMATCH[1]}" -eq 26 ] && [ "${BASH_REMATCH[2]}" -lt 1 ]; }; then
      echo "  ⚠️  $pip_cmd $pip_version は uploaded-prior-to = P2D に未対応です (pip 26.1+ が必要)" >&2
    fi
  fi
fi

exit "$failed"
