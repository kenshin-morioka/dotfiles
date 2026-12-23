local wezterm = require("wezterm")

local DEFAULT_FG = { Color = "#9a9eab" }
local DEFAULT_BG = { Color = "#333333" }

local SPACE_1 = " "
local SPACE_3 = "   "

local ICON_KEYBOARD = { Foreground = DEFAULT_FG, Text = "" }
local ICON_LEADER = { Foreground = { Color = "#ffffff" }, Text = "" }
local ICON_IME = { Foreground = DEFAULT_FG, Text = "あ" }

local function append_icon(elems, icon)
	table.insert(elems, { Foreground = icon.Foreground })
	table.insert(elems, { Background = DEFAULT_BG })
	table.insert(elems, { Text = SPACE_1 .. icon.Text .. SPACE_3 })
end

local function append_keyboard_state(elems, window)
	if window:leader_is_active() then
		append_icon(elems, ICON_LEADER)
		return
	end

	append_icon(elems, window:composition_status() and ICON_IME or ICON_KEYBOARD)
end

local function update_left_status(window, _pane)
	local elems = {}

	append_keyboard_state(elems, window)

	window:set_left_status(wezterm.format(elems))
end

local ICON_HOST = { Foreground = { Color = "#75b1a9" }, Text = "" }
local ICON_CWD = { Foreground = { Color = "#92aac7" }, Text = "" }
local ICON_DATE = { Foreground = { Color = "#ffccac" }, Text = "󱪺" }
local ICON_TIME = { Foreground = { Color = "#b2babe" }, Text = "" }
local ICON_BATTERY = { Foreground = { Color = "#dfe166" }, Text = "" }

local function append_icon_with_text(elems, icon, str)
	table.insert(elems, { Foreground = icon.Foreground })
	table.insert(elems, { Background = DEFAULT_BG })
	table.insert(elems, { Text = icon.Text .. SPACE_1 })

	table.insert(elems, { Foreground = DEFAULT_FG })
	table.insert(elems, { Background = DEFAULT_BG })
	table.insert(elems, { Text = str .. SPACE_3 })
end

local function append_host_and_cwd(elems, pane)
	local uri = pane:get_current_working_dir()

	if not uri then
		return
	end

	local host, cwd

	if type(uri) == "userdata" then
		-- 新しい wezterm では Url オブジェクトが返る
		host = uri.host or ""
		cwd = uri.file_path
	else
		-- 旧バージョンでは "file://host/path" 形式の文字列が返る
		local rest = uri:sub(8)
		local slash = rest:find("/")

		if not slash then
			return
		end

		host = rest:sub(1, slash - 1)
		cwd = rest:sub(slash)
	end

	local dot = host:find("[.]")

	append_icon_with_text(elems, ICON_HOST, dot and host:sub(1, dot - 1) or host)
	append_icon_with_text(elems, ICON_CWD, cwd)
end

local function append_date(elems)
	append_icon_with_text(elems, ICON_DATE, wezterm.strftime("%a %b %-d"))
end

local function append_time(elems)
	append_icon_with_text(elems, ICON_TIME, wezterm.strftime("%H:%M"))
end

local function append_battery(elems, window)
	if not window:get_dimensions().is_full_screen then
		return
	end

	for _, b in ipairs(wezterm.battery_info()) do
		append_icon_with_text(elems, ICON_BATTERY, string.format("%.0f%%", b.state_of_charge * 100))
	end
end

local function update_right_status(window, pane)
	local elems = {}

	append_host_and_cwd(elems, pane)
	append_date(elems)
	append_battery(elems, window)
	append_time(elems)

	window:set_right_status(wezterm.format(elems))
end

wezterm.on("update-status", function(window, pane)
	update_left_status(window, pane)
	update_right_status(window, pane)
end)
