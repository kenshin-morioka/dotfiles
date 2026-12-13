local wezterm = require("wezterm")

-- WEZTERM_CONFIG_FILE で設定ファイルを直接指定した場合 (Windows から WSL 内のリポジトリを参照する構成)、
-- WezTerm はその親ディレクトリを require の探索パスに入れないため、自前で追加する
local config_dir = wezterm.config_file:match("^(.*)[/\\][^/\\]*$")
if config_dir then
	package.path = config_dir .. "/?.lua;" .. config_dir .. "/?/init.lua;" .. package.path
end

local format = require("format")
local config = wezterm.config_builder()

config.max_fps = 120
config.automatically_reload_config = true
config.font_size = 15.0
-- macOS の WezTerm は CoreText 経由の CJK フォールバックが効かず「帰」などが豆腐になることがあるため、
-- ヒラギノを明示する。先頭の JetBrains Mono は内蔵の既定フォント
if wezterm.target_triple:find("darwin") then
	config.font = wezterm.font_with_fallback({ "JetBrains Mono", "Hiragino Sans" })
end
-- use_ime = true は macOS の PressAndHold と競合しキー長押し後に文字入力不能になる
-- (macOS 26.5 以降)。`make macos-defaults` で PressAndHold の無効化が必要
config.use_ime = true
config.macos_window_background_blur = 20
-- Windows では WSL2 の Ubuntu を既定のドメインにして、起動時に WSL のホームでシェルを開く
if wezterm.target_triple:find("windows") then
	-- ディストリ名は windows/setup.ps1 が WEZTERM_WSL_DISTRO に設定する (未設定なら Ubuntu)
	local distro = os.getenv("WEZTERM_WSL_DISTRO") or "Ubuntu"
	config.wsl_domains = {
		{ name = "WSL:" .. distro, distribution = distro, default_cwd = "~" },
	}
	config.default_domain = "WSL:" .. distro
end
config.window_decorations = "RESIZE"
config.show_new_tab_button_in_tab_bar = false
config.tab_max_width = 32

config.window_frame = {
	font = wezterm.font({ family = "Roboto", weight = "Bold" }),
	font_size = 13.0,
	inactive_titlebar_bg = "none",
	active_titlebar_bg = "none",
}

config.colors = {
	foreground = "#d0d0d0",
	split = "#e8a000",
	tab_bar = {
		inactive_tab_edge = "none",
	},
}

local SOLID_LEFT_ARROW = wezterm.nerdfonts.ple_lower_right_triangle
local SOLID_RIGHT_ARROW = wezterm.nerdfonts.ple_upper_left_triangle

wezterm.on("format-tab-title", function(tab, _tabs, _panes, _config, _hover, max_width)
	local background = "#5c6d74"
	local foreground = "#FFFFFF"
	local edge_background = "none"

	if tab.is_active then
		background = "#ae8b2d"
		foreground = "#FFFFFF"
	end

	local edge_foreground = background
	local title = "   " .. wezterm.truncate_right(format.tab_label(tab.active_pane), max_width - 1) .. "   "

	return {
		{ Background = { Color = edge_background } },
		{ Foreground = { Color = edge_foreground } },
		{ Text = SOLID_LEFT_ARROW },
		{ Background = { Color = background } },
		{ Foreground = { Color = foreground } },
		{ Text = title },
		{ Background = { Color = edge_background } },
		{ Foreground = { Color = edge_foreground } },
		{ Text = SOLID_RIGHT_ARROW },
	}
end)

-- マウス選択の完了時にシステムクリップボードへコピーする。
-- 新しい WezTerm では PrimarySelection 宛てのコピーが macOS で無効なことがあるため Clipboard を明示する。
-- 選択なしのクリック時はリンクを開く
local act = wezterm.action
config.mouse_bindings = {}
for _, streak in ipairs({ 1, 2, 3 }) do
	for _, mods in ipairs({ "NONE", "SHIFT", "ALT", "SHIFT|ALT" }) do
		table.insert(config.mouse_bindings, {
			event = { Up = { streak = streak, button = "Left" } },
			mods = mods,
			action = act.CompleteSelectionOrOpenLinkAtMouseCursor("ClipboardAndPrimarySelection"),
		})
	end
end

local keybind = require("keybinds")
config.disable_default_key_bindings = true
config.keys = keybind.keys
config.key_tables = keybind.key_tables
config.leader = { key = "a", mods = "CTRL", timeout_milliseconds = 2000 }

local background = require("background")
config.background = background.default

-- 背景透過トグル（LEADER + b で opacity 0.85 ⇄ 1.0 を切り替え）
-- automatically_reload_config による再評価で状態がリセットされないよう、未設定 (または旧基準値 0.70 が残っている) ときだけ初期化する
if wezterm.GLOBAL.opacity == nil or wezterm.GLOBAL.opacity == 0.70 then
	wezterm.GLOBAL.opacity = background.default_opacity
end

wezterm.on("toggle-opacity", function(window, _pane)
	if wezterm.GLOBAL.opacity == background.default_opacity then
		wezterm.GLOBAL.opacity = 1.0
	else
		wezterm.GLOBAL.opacity = background.default_opacity
	end
	window:set_config_overrides({
		background = background.create(wezterm.GLOBAL.opacity),
	})
end)

require("status")

config.status_update_interval = 1000

return config
