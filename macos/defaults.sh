#!/bin/bash
set -euo pipefail

if [ "$(uname -s)" != Darwin ]; then
  echo "❌ macOS 専用のスクリプトです" >&2
  exit 1
fi

# macOS の defaults を適用するスクリプト。冪等なので何度実行してもよい。
# NSGlobalDomain 系はアプリの再起動 (確実なのは再ログイン) 後に反映される。

# --------------------------------------
# キーボード
#
# キーリピートを最速化 (システム設定のスライダー最速値より速い)
# KeyRepeat: リピート間隔 (2 = 30ms)
defaults write NSGlobalDomain KeyRepeat -int 2
# InitialKeyRepeat: リピート開始までの待ち (15 = 225ms)
defaults write NSGlobalDomain InitialKeyRepeat -int 15

# キー長押し時のアクセント文字ポップアップ (PressAndHold) を全アプリで無効化し、
# 長押し = キーリピートにする (vim のカーソル移動等に必要)
defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool false

# WezTerm: PressAndHold 無効化 (グローバル設定に加えて個別にも明示)。
# macOS 26.5 以降、PressAndHold と WezTerm の IME 連携 (use_ime = true) が競合し、
# キー長押し (例: nvim で j 押しっぱなし) 後にそのウィンドウ全体で文字入力が
# 効かなくなるため必須 (発生時は入力ソース切替で復旧可能)。
defaults write com.github.wez.wezterm ApplePressAndHoldEnabled -bool false

# 内蔵キーボードの Caps Lock と Control を入れ替える
# (システム設定 > キーボード > 修飾キー と同じ値。再ログイン後に反映)。
# キー名の 0-0-0 は Apple Silicon 内蔵キーボードの VendorID-ProductID-0。
# 値は HID usage (0x700000000 + usage): 0x39 = Caps Lock / 0xE0 = 左 Control / 0xE4 = 右 Control
modifier_mapping() {
  printf '<dict><key>HIDKeyboardModifierMappingSrc</key><integer>%d</integer><key>HIDKeyboardModifierMappingDst</key><integer>%d</integer></dict>' "$1" "$2"
}
caps_lock=$((0x700000039))
left_control=$((0x7000000E0))
right_control=$((0x7000000E4))
defaults -currentHost write -g com.apple.keyboard.modifiermapping.0-0-0 -array \
  "$(modifier_mapping "${right_control}" "${caps_lock}")" \
  "$(modifier_mapping "${left_control}" "${caps_lock}")" \
  "$(modifier_mapping "${caps_lock}" "${right_control}")"

# Caps Lock キーで「あ/A」(ABC 入力モード) を切り替える
# (システム設定 > キーボード > 入力ソース。上の入れ替えにより物理 Control キーで切り替わる)
defaults write NSGlobalDomain TISRomanSwitchState -int 1

# --------------------------------------
# Finder
#
defaults write NSGlobalDomain AppleShowAllExtensions -bool true
defaults write com.apple.finder ShowPathbar -bool true
defaults write com.apple.finder ShowStatusBar -bool true
# 検索のデフォルト対象を Mac 全体ではなくカレントフォルダにする
defaults write com.apple.finder FXDefaultSearchScope -string "SCcf"
defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false

# --------------------------------------
# スクリーンショット
#
# 保存先を ~/Screenshots に変更 (デスクトップが散らからないように)
mkdir -p "${HOME}/Screenshots"
defaults write com.apple.screencapture location -string "${HOME}/Screenshots"
defaults write com.apple.screencapture disable-shadow -bool true
defaults write com.apple.screencapture type -string "png"

# --------------------------------------
# .DS_Store
#
defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true
defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true

# --------------------------------------
# Dock
#
defaults write com.apple.dock autohide -bool true
defaults write com.apple.dock autohide-delay -float 0
defaults write com.apple.dock autohide-time-modifier -float 0.4

# --------------------------------------
# ホットコーナー
#
# 値: 1 = なし / 4 = デスクトップ / 11 = アプリ (旧 Launchpad) / 12 = 通知センター
# modifier は同時に押す修飾キー (0 = なし)
defaults write com.apple.dock wvous-tl-corner -int 4
defaults write com.apple.dock wvous-tl-modifier -int 0
defaults write com.apple.dock wvous-tr-corner -int 12
defaults write com.apple.dock wvous-tr-modifier -int 0
defaults write com.apple.dock wvous-bl-corner -int 1
defaults write com.apple.dock wvous-bl-modifier -int 0
defaults write com.apple.dock wvous-br-corner -int 11
defaults write com.apple.dock wvous-br-modifier -int 0

# --------------------------------------
# 反映
#
for app in Finder Dock SystemUIServer; do
  killall "${app}" >/dev/null 2>&1 || true
done

echo "✅ macOS defaults を適用しました (キーボード系は再ログイン後に完全反映)"
