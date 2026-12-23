local wezterm = require("wezterm")

local function base_name(path)
	-- string.gsub は (文字列, 置換回数) の 2 値を返すため括弧で 1 値に絞る
	return (string.gsub(path, "(.*[/\\])(.*)", "%2"))
end

local function expand_tilde(p)
	if p:sub(1, 1) == "~" then
		return wezterm.home_dir .. p:sub(2)
	end
	return p
end

local function read_file(path)
	local f = io.open(path, "r")
	if not f then
		return nil
	end
	local content = f:read("*a")
	f:close()
	return content
end

local function find_ghq_root_in_gitconfig(path, depth, visited)
	if depth > 5 then
		return nil
	end
	visited = visited or {}
	if visited[path] then
		return nil
	end
	visited[path] = true

	local content = read_file(path)
	if not content then
		return nil
	end

	local section
	local includes = {}
	for line in content:gmatch("[^\n]+") do
		local s = line:match("^%s*%[([^%]]+)%]")
		if s then
			section = s:gsub("%s.*", "")
		elseif section == "ghq" then
			local root = line:match("^%s*root%s*=%s*(.-)%s*$")
			if root and #root > 0 then
				root = root:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
				return expand_tilde(root)
			end
		elseif section == "include" then
			local include_path = line:match("^%s*path%s*=%s*(.-)%s*$")
			if include_path and #include_path > 0 then
				table.insert(includes, expand_tilde(include_path))
			end
		end
	end

	for _, include_path in ipairs(includes) do
		local ghq_root = find_ghq_root_in_gitconfig(include_path, depth + 1, visited)
		if ghq_root then
			return ghq_root
		end
	end

	return nil
end

-- run_child_process は config 読み込み中は coroutine 外で yield 不能なため使わない。
local function resolve_ghq_root()
	local env_root = os.getenv("GHQ_ROOT")
	if env_root and #env_root > 0 then
		return expand_tilde(env_root)
	end

	for _, path in ipairs({
		wezterm.home_dir .. "/.gitconfig",
		wezterm.home_dir .. "/.config/git/config",
	}) do
		local ghq_root = find_ghq_root_in_gitconfig(path, 0, nil)
		if ghq_root then
			return ghq_root
		end
	end

	return wezterm.home_dir .. "/ghq"
end

local GHQ_ROOT = resolve_ghq_root()

local function pane_cwd_path(pane)
	local cwd = pane.current_working_dir
	if not cwd then
		return nil
	end
	if type(cwd) == "string" then
		-- 古い wezterm では "file://host/path" 形式の文字列
		return (cwd:gsub("^file://[^/]*", ""))
	end
	return cwd.file_path
end

local M = {}

function M.tab_title(pane)
	local fallback = base_name(pane.title)
	local path = pane_cwd_path(pane)
	if not path then
		return fallback
	end

	if path == GHQ_ROOT or path:sub(1, #GHQ_ROOT + 1) == GHQ_ROOT .. "/" then
		local rel = path:sub(#GHQ_ROOT + 2)
		local _host, _owner, repo = rel:match("^([^/]+)/([^/]+)/([^/]+)")
		if repo then
			return repo
		end
	end

	local repo = path:match("/[^/]+%.[^/]+/[^/]+/([^/]+)")
	if repo then
		return repo
	end

	local home = wezterm.home_dir
	if path == home then
		return "~"
	end
	if path:sub(1, #home + 1) == home .. "/" then
		return "~/" .. path:sub(#home + 2)
	end

	return fallback
end

wezterm.on("format-window-title", function(tab)
	return base_name(tab.active_pane.foreground_process_name)
end)

return M
