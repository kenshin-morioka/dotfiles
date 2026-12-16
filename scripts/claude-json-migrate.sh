#!/usr/bin/env bash
# 旧構成の ~/.claude.json (このリポジトリの claude.json へのリンク) を実ファイルに戻す。Claude Code を終了してから実行する
set -euo pipefail
# mise を介さず直接実行されたときは、このファイルの位置からリポジトリのルートを求める
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
dst="$HOME/.claude.json"
src="$MISE_PROJECT_ROOT/claude.json"
# Claude Code が同じ場所に作る一時ファイルが残っていれば知らせる
report_leftovers() {
  local leftovers
  leftovers=$(find "$MISE_PROJECT_ROOT" -maxdepth 1 -name 'claude.json.tmp.*' -exec printf '   %s\n' {} +)
  if [ -n "$leftovers" ]; then
    echo "⚠️  Claude Code の一時ファイルが残っています。不要なら削除してください:" >&2
    echo "$leftovers" >&2
  fi
}
if [ ! -L "$dst" ]; then
  if [ ! -e "$dst" ] && [ -e "$src" ]; then
    # ~/.claude.json が無く、リポジトリ側にだけ残っている。そのコピーが唯一の可能性があるので消すよう促さない
    echo "❌ ~/.claude.json がありません。$src が唯一のコピーの可能性があるため、内容を確認して必要なら ~/.claude.json に移してください" >&2
    report_leftovers
    exit 1
  fi
  echo "✅ ~/.claude.json はリンクではないため、移行は不要です"
  # 内容が ~/.claude.json と同じとは限らないため自動では消さない
  [ ! -e "$src" ] || echo "⚠️  $src が残っています。不要なら削除してください" >&2
  report_leftovers
  exit 0
fi
# 文字列の完全一致に加え、相対パスのリンクや親ディレクトリ経由のリンクも同じファイルとして扱う
if [ "$(readlink "$dst")" != "$src" ] && ! [ "$dst" -ef "$src" ]; then
  echo "❌ ~/.claude.json が $src 以外を指しています ($(readlink "$dst"))。手動で確認してください" >&2
  exit 1
fi
if [ ! -f "$src" ]; then
  echo "❌ リンク先の $src がありません" >&2
  exit 1
fi
if ! command -v pgrep >/dev/null 2>&1; then
  echo "❌ pgrep が無いため、Claude Code が実行中か確認できません" >&2
  exit 1
fi
# 自分のユーザーのプロセスだけを見る。macOS の pgrep は既定で自分の祖先 (この移行を実行している
# Claude Code 自身) を結果から外すため -a で含める。Linux (procps) は祖先を外さず、-a は別の意味
# (コマンドラインを表示) なので付けない
rc=0
if [ "$(uname)" = "Darwin" ]; then
  pids=$(pgrep -a -u "$(id -u)" -x 'claude|claude\.exe') || rc=$?
else
  pids=$(pgrep -u "$(id -u)" -x 'claude|claude\.exe') || rc=$?
fi
if [ "$rc" -eq 0 ]; then
  echo "❌ 実行中の Claude Code があるため中止しました。すべて終了してから再実行してください" >&2
  # 一覧は参考表示 (pgrep の後に終了したプロセスがあると ps が失敗するため無視する)
  ps -o pid=,args= -p "$(echo "$pids" | paste -sd, -)" >&2 || true
  exit 1
elif [ "$rc" -ne 1 ]; then
  echo "❌ Claude Code が実行中か確認できませんでした (pgrep の終了コード: $rc)" >&2
  exit 1
fi
# 先に複製して検証し、最後に rename でリンクを差し替える (途中で失敗してもリンクと元ファイルはそのまま残る)
tmp=$(mktemp "$dst.migrate.XXXXXX")
trap 'rm -f "$tmp"' EXIT
cp "$src" "$tmp"
chmod 600 "$tmp"
if ! cmp -s "$src" "$tmp"; then
  echo "❌ 複製の検証に失敗しました。何も変更していません" >&2
  exit 1
fi
mv -f "$tmp" "$dst"
if [ -L "$dst" ] || ! cmp -s "$src" "$dst"; then
  echo "❌ 差し替え後の検証に失敗しました。$src は残しています" >&2
  exit 1
fi
echo "✅ ~/.claude.json を実ファイルに戻しました"
# 公開リポジトリの作業ツリーに機密を残さないよう、同じ内容だと確かめた元ファイルを消す
# (消した直後の電源断で新ファイルが未反映のまま元ファイルだけ失われないよう、先にディスクへ書き出す)
sync
rm "$src"
echo "🗑️  $src を削除しました"
report_leftovers
