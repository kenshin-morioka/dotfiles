#!/bin/bash
set -euo pipefail

if [ "$(uname -s)" != Darwin ]; then
  echo "❌ macOS 専用のスクリプトです" >&2
  exit 1
fi

# 単位は 15ms
defaults write NSGlobalDomain KeyRepeat -int 2
defaults write NSGlobalDomain InitialKeyRepeat -int 15

defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool false

# macOS 26.5 以降、PressAndHold と WezTerm の IME 連携 (use_ime = true) が競合し、
# キー長押し後にそのウィンドウ全体で文字入力が効かなくなるため必須 (発生時は入力ソース切替で復旧可能)。
defaults write com.github.wez.wezterm ApplePressAndHoldEnabled -bool false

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

# Caps Lock キーで「あ/A」を切り替える (上の入れ替えにより物理 Control キーで切り替わる)
defaults write NSGlobalDomain TISRomanSwitchState -int 1

defaults write NSGlobalDomain AppleShowAllExtensions -bool true
defaults write com.apple.finder ShowPathbar -bool true
defaults write com.apple.finder ShowStatusBar -bool true
# SCcf = カレントフォルダ
defaults write com.apple.finder FXDefaultSearchScope -string "SCcf"
defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false

mkdir -p "${HOME}/Screenshots"
defaults write com.apple.screencapture location -string "${HOME}/Screenshots"
defaults write com.apple.screencapture disable-shadow -bool true
defaults write com.apple.screencapture type -string "png"

defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true
defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true

defaults write com.apple.dock autohide -bool true
defaults write com.apple.dock autohide-delay -float 0
defaults write com.apple.dock autohide-time-modifier -float 0.4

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

for app in Finder Dock SystemUIServer; do
  killall "${app}" >/dev/null 2>&1 || true
done

echo "✅ macOS defaults を適用しました (キーボード系は再ログイン後に完全反映)"
