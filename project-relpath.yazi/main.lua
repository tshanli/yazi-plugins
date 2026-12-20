-- Session state lives in the sync context (`st`, shared by all ya.sync blocks).
-- `setup` records the directory yazi starts in (on the first `cd` event); the
-- project root is resolved lazily (async, needs fs.cha) and cached for the
-- whole session.

local is_win = ya.target_family() == "windows"

local get_state = ya.sync(function(st)
	local paths = {}
	for _, f in pairs(cx.active.selected) do
		paths[#paths + 1] = tostring(f.url)
	end
	if #paths == 0 then
		local h = cx.active.current.hovered
		if h then
			paths[1] = tostring(h.url)
		end
	end
	table.sort(paths)
	return paths, st.start or tostring(cx.active.current.cwd), st.root
end)

local set_root = ya.sync(function(st, root)
	st.root = root
end)

local function find_root(start)
	local p = Url(start)
	while p do
		if fs.cha(p:join(".git")) then
			return tostring(p)
		end
		p = p.parent
	end
	return start
end

-- Only Windows uses `\` as a separator; on Unix it is a legal filename char.
local function norm(s)
	if is_win then
		s = s:gsub("\\", "/")
	end
	return (s:gsub("(.)/+$", "%1"))
end

-- Path relative to the project root; absolute path if outside of it.
local function relative(full, root)
	local f, r = norm(full), norm(root)
	if f == r then
		return "."
	end
	local prefix = r == "/" and "/" or r .. "/"
	if f:sub(1, #prefix) == prefix then
		return f:sub(#prefix + 1)
	end
	return full
end

return {
	setup = function(st)
		-- `cx` does not exist yet while init.lua runs, so record the start
		-- directory on the first `cd` event, then unsubscribe.
		ps.sub("cd", function()
			if not st.start then
				st.start = tostring(cx.active.current.cwd)
			end
			ps.unsub("cd")
		end)
	end,

	entry = function()
		local paths, start, root = get_state()
		if #paths == 0 then
			return
		end
		if not root then
			root = find_root(start)
			set_root(root)
		end

		local out = {}
		for _, p in ipairs(paths) do
			out[#out + 1] = relative(p, root)
		end
		local text = table.concat(out, "\n")

		ya.clipboard(text)
		ya.notify { title = "Project Relative Path", content = text, timeout = 2 }
	end,
}
