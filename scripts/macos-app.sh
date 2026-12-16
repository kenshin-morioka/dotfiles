#!/usr/bin/env bash
# Finder のダブルクリックで Neovim を開く .app を ~/Applications に生成する (macOS 専用)
set -euo pipefail
# mise を介さず直接実行されたときは、このファイルの位置からリポジトリのルートを求める
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
if [ "$(uname -s)" != Darwin ]; then
  echo "❌ macOS 専用のタスクです"
  exit 1
fi
app_name="OpenInNeovim"
app_dst="$HOME/Applications/$app_name.app"
app_src="$MISE_PROJECT_ROOT/macos/$app_name.applescript"
app_icon_src="$MISE_PROJECT_ROOT/macos/icons/$app_name.png"
app_id="com.kenshin-morioka.openinneovim"
lsregister="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"

echo "🛠  $app_name.app をビルド中..."
mkdir -p "$HOME/Applications"
rm -rf "$app_dst"
osacompile -o "$app_dst" "$app_src"
# osacompile 既定では CFBundleIdentifier が空で Launch Services がデフォルトハンドラ登録を拒否するため埋める
plist="$app_dst/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Delete :CFBundleIdentifier" "$plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string $app_id" "$plist"
# Neovim ロゴ PNG をマルチ解像度 .icns にして差し替え。
# osacompile の `on open` ハンドラ付き .app は droplet 扱いで CFBundleIconFile=droplet なので droplet.icns を上書きする。
# また Assets.car (compiled icon catalog) が .icns より優先されるため削除する。
iconset="$(mktemp -d)/$app_name.iconset"
mkdir -p "$iconset"
for size in 16 32 64 128 256 512; do
  sips -z "$size" "$size" "$app_icon_src" --out "$iconset/icon_${size}x${size}.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app_dst/Contents/Resources/droplet.icns"
cp "$app_dst/Contents/Resources/droplet.icns" "$app_dst/Contents/Resources/applet.icns"
rm -f "$app_dst/Contents/Resources/Assets.car"
codesign --force --deep --sign - "$app_dst"
"$lsregister" -f "$app_dst"
echo "✅ $app_dst を生成しました (bundle id: $app_id)"
echo "   Finder で対象ファイルを右クリック → 情報を見る → このアプリケーションで開く → $app_name → すべてを変更"
