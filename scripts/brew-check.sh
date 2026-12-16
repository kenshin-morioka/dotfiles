#!/usr/bin/env bash
# Brewfile の配布終了パッケージ・非公式 tap と、Brewfile 外の残留物・リンク切れを検出する
# shellcheck disable=SC2001  # 複数行の各行を加工するため sed を使う (${変数//検索/置換} では読みにくくなる)
set -euo pipefail
# mise を介さず直接実行されたときは、このファイルの位置からリポジトリのルートを求める
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
brewfile="$MISE_PROJECT_ROOT/homebrew/Brewfile"
echo "🔍 Brewfile をチェック中..."
errors=0

# 非公式 tap は Homebrew 7 以降 trust が必要になり、新規マシンの brew bundle が失敗する
taps=$(brew bundle list --tap --file="$brewfile")
if [ -n "$taps" ]; then
  echo "❌ Brewfile に非公式 tap があります (新規マシンでは trust 必須で失敗します。mise 管理等へ移行してください):"
  echo "$taps" | sed 's/^/   /'
  errors=1
fi

# deprecated / disabled なパッケージは配布終了 (予定) で、新規インストールが失敗しうる
status_filter='"\(.name // .token) (\(if .disabled then "disabled" else "deprecated" end): \(.disable_reason // .deprecation_reason // "理由不明"))"'
formulae=$(brew bundle list --formula --file="$brewfile")
# cask は macOS 専用 (Linuxbrew には無い)
casks=""
[ "$(uname -s)" != Darwin ] || casks=$(brew bundle list --cask --file="$brewfile")
# パイプラインやコマンド置換の中では brew info の失敗で止まらず、チェックが素通りするため個別に代入する
formula_info='{"formulae":[],"casks":[]}'
cask_info='{"formulae":[],"casks":[]}'
# shellcheck disable=SC2086  # 改行区切りのパッケージ名を引数に展開する
[ -z "$formulae" ] || formula_info=$(brew info --json=v2 --formula $formulae)
# shellcheck disable=SC2086
[ -z "$casks" ] || cask_info=$(brew info --json=v2 --cask $casks)
deprecated=$(printf '%s\n' "$formula_info" "$cask_info" | jq -r "(.formulae + (.casks // []))[] | select(.deprecated or .disabled) | $status_filter")
if [ -n "$deprecated" ]; then
  echo "❌ Brewfile に配布終了 (予定) のパッケージがあります。代替へ移行してください:"
  echo "$deprecated" | sed 's/^/   /'
  errors=1
fi

# Brewfile 外の残留物は、このマシンでだけ動いて新規マシンで再現しない状態の原因になる
extra_taps=$(comm -23 <(brew tap | grep -v '^homebrew/' | sort) <(echo "$taps" | sort))
extra_formulae=$(comm -23 <(brew list --formula --full-name --installed-on-request | sort) <(echo "$formulae" | sort))
extra_casks=""
[ "$(uname -s)" != Darwin ] || extra_casks=$(comm -23 <(brew list --cask | sort) <(echo "$casks" | sort))
if [ -n "$extra_taps$extra_formulae$extra_casks" ]; then
  echo "⚠️  Brewfile にないパッケージがインストールされています (不要なら brew bundle cleanup --force --file=$brewfile で削除、必要なら mise run brew-sync で追記):"
  [ -z "$extra_taps" ] || echo "$extra_taps" | sed 's/^/   tap  /'
  [ -z "$extra_formulae" ] || echo "$extra_formulae" | sed 's/^/   brew /'
  [ -z "$extra_casks" ] || echo "$extra_casks" | sed 's/^/   cask /'
fi
installed_deprecated=$(brew info --installed --json=v2 | jq -r "(.formulae + (.casks // []))[] | select(.deprecated or .disabled) | $status_filter")
if [ -n "$installed_deprecated" ]; then
  echo "⚠️  配布終了 (予定) のパッケージがインストールされています:"
  echo "$installed_deprecated" | sed 's/^/   /'
fi
# 依存ライブラリだけ先に更新されると、依存する側が古い共有ライブラリを参照したまま壊れる (dyld: Library not loaded)。
# linkage は開発者向けコマンドで、そのまま実行すると developer mode が永続的に ON になる (brew update が stable tag でなく
# 最新コミットを追う) ため HOMEBREW_DEVELOPER をこのコマンドにだけ渡す。--test は依存宣言漏れでも失敗扱いになるため使わない。
# HOMEBREW_COLOR が設定された環境で色コードが混ざると見出しの照合が外れるため、色を無効にする。
# 警告のためのチェックなので、brew linkage 自体の失敗 (developer mode では非推奨 API の警告もエラーになる) では止めない
if linkage=$(HOMEBREW_DEVELOPER=1 HOMEBREW_NO_COLOR=1 brew linkage); then
  # formula が 1 件だけのとき brew linkage は見出し (==> Checking <formula> linkage) を出さないため、その 1 件を初期値にする
  first_formula=$(brew list --formula | sed -n 1p)
  broken_linkage=$(echo "$linkage" | awk -v formula="$first_formula" '
    /^==> Checking .* linkage$/ { formula = $3; next }
    /^[^ ].*:$/ { broken = ($0 == "Missing libraries:" || $0 == "Broken dependencies:"); next }
    broken && /^  / { sub(/^ +/, ""); print formula ": " $0 }')
  if [ -n "$broken_linkage" ]; then
    echo "⚠️  依存ライブラリが見つからない formula があります (brew upgrade <formula> で直らなければ bottle の更新待ち、または brew reinstall --build-from-source <formula>):"
    echo "$broken_linkage" | sed 's/^/   /'
  fi
else
  echo "⚠️  brew linkage に失敗したため、リンク切れを確認できませんでした"
fi

if [ "$errors" -ne 0 ]; then
  exit 1
fi
echo "✅ Brewfile に問題はありません"
