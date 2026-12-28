-- A full-file diff of the index against the working buffer (`:Pulse git_review`).
-- This file holds the session: its windows, events and keys. The rest of the folder:
--   side     staged pane in native diff mode
--   inline   removed lines as virtual rows
--   actions  restore, stage, open
--   cursor   buffer lines <-> diff rows
--   style    highlights, gutter, header
--   keys     maps on the working buffer
--   repo     reading and writing the index
--   hunk     line arithmetic
local git = require("pulse.navigators.git.cmd")
local diff = require("pulse.ui.diff")
local view = require("pulse.panel_view")
local action_menu = require("pulse.action_menu")
local config = require("pulse.config")
local repo = require("pulse.navigators.git.diff.repo")
local style = require("pulse.navigators.git.diff.style")
local cursor = require("pulse.navigators.git.diff.cursor")
local side = require("pulse.navigators.git.diff.side")
local inline = require("pulse.navigators.git.diff.inline")
local actions = require("pulse.navigators.git.diff.actions")
local keys = require("pulse.navigators.git.diff.keys")

local M = {}
local R

local function current()
	return R and R.files[R.idx]
end

local function render(focus)
	if
		not R
		or not vim.api.nvim_win_is_valid(R.win)
		or vim.api.nvim_win_get_buf(R.win) ~= R.work
		or (R.left and not vim.api.nvim_win_is_valid(R.left))
	then
		return
	end
	local f = current()
	local entry = repo.index_entry(f)
	local old, ok, eol = {}, false, true
	if entry then
		if R.entry and entry.sha == R.entry.sha and R.old_ok then
			old, ok, eol = R.old, R.old_ok, R.old_eol
		else
			old, ok, eol = repo.index_lines(entry)
		end
	end
	local new = actions.work_lines(R)
	local disk, readable = view.read_file_lines(f.abs)
	local placeholder = not readable and disk or view.classify(#table.concat(new, "\n"))
	if not placeholder then
		for _, line in ipairs(new) do
			if line:find("\n", 1, true) then
				placeholder = { "Binary file - preview not shown" }
				break
			end
		end
	end
	R.entry, R.old, R.old_eol, R.old_ok = entry, old, eol, ok
	R.tick = vim.api.nvim_buf_get_changedtick(R.work)
	R.rows = {}
	local lines = {}
	if ok and not placeholder then
		local opts = { context = -1, algorithm = "histogram" }
		if R.left then
			opts.algorithm = vim.o.diffopt:match("algorithm:([^,]+)") or "myers"
			opts.indent_heuristic = vim.tbl_contains(vim.opt.diffopt:get(), "indent-heuristic")
		end
		R.rows = diff.rows(old, new, opts)
		for i, row in ipairs(R.rows) do
			lines[i] = row.text
		end
	else
		lines = placeholder or (entry and old or { "Review unavailable for this index entry" })
	end
	R.width = math.max(2, #tostring(math.max(#old, #new)))
	local first = cursor.index(R)
	if R.left then
		side.render(R, old, lines, ok and not placeholder, focus, first)
	else
		inline.render(R, old, new, focus, first)
	end
	style.winbar(R)
end

local function release_work()
	keys.unmap(R)
	if vim.api.nvim_buf_is_valid(R.work) then
		inline.clear(R.work)
	end
end

local show
local function watch(f)
	if R.watcher then
		R.watcher:stop()
	else
		R.watcher = vim.uv.new_fs_event()
	end
	local review = R
	R.watcher:start(
		f.abs,
		{},
		vim.schedule_wrap(function()
			if R ~= review or current() ~= f then
				return
			end
			local tick = R.tick
			vim.cmd("checktime " .. R.work)
			if vim.api.nvim_buf_get_changedtick(R.work) ~= tick then
				R.viewed[f.path] = nil
			end
			render()
			watch(f)
		end)
	)
end

function M.refresh()
	if not R then
		return
	end
	local f = current()
	local files = repo.changed_files()
	-- Keep the current file reviewable after its last change is reverted or staged.
	if f and not vim.iter(files):any(function(g)
		return g.path == f.path
	end) then
		table.insert(files, math.min(R.idx, #files + 1), f)
	end
	R.files, R.idx = files, 1
	for i, g in ipairs(files) do
		if f and f.path == g.path then
			R.idx = i
		end
	end
end

show = function(i)
	R.switching = true
	if R.work then
		release_work()
	end
	R.idx = math.max(1, math.min(i, #R.files))
	local f = current()
	if R.left then
		R.review_name = "diff://" .. f.path
		if vim.api.nvim_buf_get_name(R.buf) ~= R.review_name then
			vim.api.nvim_buf_set_name(R.buf, R.review_name)
		end
	end
	R.work = vim.fn.bufadd(f.abs)
	vim.fn.bufload(R.work)
	vim.bo[R.work].autoread = true
	vim.bo[R.work].buflisted = true
	vim.cmd("checktime " .. R.work)
	vim.api.nvim_win_set_buf(R.win, R.work)
	vim.api.nvim_set_current_win(R.win)
	keys.map(R)
	if R.left then
		vim.treesitter.stop(R.buf)
		vim.bo[R.buf].filetype = vim.filetype.match({ filename = f.path }) or "text"
		pcall(vim.treesitter.start, R.buf, vim.bo[R.buf].filetype)
	end
	R.switching = false
	render(true)
	watch(f)
end

local function step(direction)
	if R then
		M.refresh()
		show(R.idx + direction)
	end
end

function M.previous_file()
	step(-1)
end

function M.next_file()
	step(1)
end

function M.statuscolumn()
	return R and style.statuscolumn(R) or ""
end

function M.foldexpr()
	if not R then
		return 0
	end
	for line = math.max(1, vim.v.lnum - 3), vim.v.lnum + 3 do
		local index = cursor.row_index(R, R.win, line)
		if index and R.rows[index].hunk then
			return 0
		end
	end
	return 1
end

-- Also for users' own mappings, which may run anywhere.
for _, name in ipairs({ "restore_hunk", "restore_line", "stage_hunk", "stage_file" }) do
	M[name] = function()
		local win = vim.api.nvim_get_current_win()
		if not R or (win ~= R.win and win ~= R.left) then
			vim.notify("Open :Pulse git_review first", vim.log.levels.WARN)
			return
		end
		actions[name](R)
	end
end

-- The review has its own file header. Hide the global tabline only while
-- its tab is active, restoring the user's preference when leaving it.
local function hide_tabline()
	if R and R.saved_tabline == nil then
		R.saved_tabline = vim.o.showtabline
		vim.o.showtabline = 0
	end
end

local function restore_tabline()
	if R and R.saved_tabline ~= nil then
		if vim.o.showtabline == 0 then
			vim.o.showtabline = R.saved_tabline
		end
		R.saved_tabline = nil
	end
end

local function teardown()
	local r = R
	if not r then
		return
	end
	restore_tabline()
	if r.work then
		release_work()
	end
	R = nil
	if r.watcher then
		r.watcher:stop()
		r.watcher:close()
	end
	pcall(vim.api.nvim_del_augroup_by_id, r.group)
	return r
end

local function restore_window(r, win)
	if not win or not vim.api.nvim_win_is_valid(win) then
		return
	end
	if vim.wo[win].diff then
		style.diffoff(win)
	end
	for name, value in pairs(r.window_options) do
		vim.wo[win][name] = value
	end
end

local function close_left(r)
	if r.left and vim.api.nvim_win_is_valid(r.left) then
		vim.api.nvim_win_close(r.left, true)
	end
end

function M.close()
	local r = teardown()
	if not r or not vim.api.nvim_tabpage_is_valid(r.tab) then
		return
	end
	if #vim.api.nvim_list_tabpages() > 1 then
		vim.cmd("tabclose " .. vim.api.nvim_tabpage_get_number(r.tab))
	else
		local win = vim.api.nvim_win_is_valid(r.win) and r.win or r.left
		if not win or not vim.api.nvim_win_is_valid(win) then
			return
		end
		if r.left then
			style.diffoff(win)
			if r.left ~= win then
				close_left(r)
			end
		end
		vim.bo[r.work].buflisted = true
		vim.api.nvim_win_set_buf(win, r.work)
		restore_window(r, win)
	end
end

-- Window and buffer events can't close windows themselves, so this closes once they are done.
local function close_later()
	local review = R
	vim.schedule(function()
		if R == review then
			M.close()
		end
	end)
end

local function toggle_viewed()
	local f = current()
	R.viewed[f.path] = not R.viewed[f.path] or nil
	if R.viewed[f.path] then
		for offset = 1, #R.files - 1 do
			local j = (R.idx - 1 + offset) % #R.files + 1
			if not R.viewed[R.files[j].path] then
				show(j)
				return
			end
		end
	end
	style.winbar(R)
end

local function run(action)
	return function()
		action(R)
	end
end

local function keymaps()
	return {
		["]c"] = {
			name = "Next hunk",
			run = function()
				cursor.jump(R, 1)
			end,
		},
		["[c"] = {
			name = "Previous hunk",
			run = function()
				cursor.jump(R, -1)
			end,
		},
		["]f"] = { name = "Next file", run = M.next_file },
		["[f"] = { name = "Previous file", run = M.previous_file },
		["do"] = { name = "Restore hunk", run = run(actions.restore_hunk) },
		["dr"] = { name = "Restore line", run = run(actions.restore_line) },
		["dp"] = { name = "Stage hunk", run = run(actions.stage_hunk) },
		["<CR>"] = { name = "Open working file", run = run(actions.edit) },
		["<leader>s"] = { name = "Stage file", run = run(actions.stage_file) },
		["<leader>v"] = { name = "Toggle viewed", run = toggle_viewed },
	}
end

-- Remembers the window's options, then applies the ones both layouts share.
local function prepare_windows(buf, win, left)
	vim.bo[buf].bufhidden = "wipe"
	if left then
		vim.bo[buf].buftype = "acwrite"
		vim.bo[buf].buflisted = true
		vim.b[buf].pulse_git_review = true
		vim.bo[buf].swapfile = false
	end
	R.window_options = {}
	for _, name in ipairs({
		"number",
		"relativenumber",
		"wrap",
		"signcolumn",
		"foldcolumn",
		"foldenable",
		"foldmethod",
		"foldexpr",
		"foldlevel",
		"cursorline",
		"cursorlineopt",
		"fillchars",
		"numberwidth",
		"statuscolumn",
		"winbar",
		"winhighlight",
	}) do
		R.window_options[name] = vim.wo[win][name]
	end
	local wo = style.base(win)
	wo.foldenable = false
	wo.foldmethod, wo.foldexpr, wo.foldlevel = "expr", "v:lua.require'pulse.navigators.git.diff'.foldexpr()", 0
	wo.fillchars = "eob: "
end

local function watch_events(buf, win, left)
	vim.api.nvim_create_autocmd("TabEnter", {
		group = R.group,
		callback = function()
			if R and vim.api.nvim_get_current_tabpage() == R.tab then
				hide_tabline()
			end
		end,
	})
	vim.api.nvim_create_autocmd("TabLeave", {
		group = R.group,
		callback = function()
			if R and vim.api.nvim_get_current_tabpage() == R.tab then
				restore_tabline()
			end
		end,
	})
	if left then
		-- Writing the review saves the real working buffer, including its normal write hooks.
		vim.api.nvim_create_autocmd("BufWriteCmd", {
			group = R.group,
			buffer = buf,
			nested = true,
			callback = function(ev)
				if ev.match ~= R.review_name then
					error("Open the working file to write to another path")
				end
				local ok, err = actions.save(R, vim.v.cmdbang == 1 and "write!" or "write")
				if not ok then
					error(err)
				end
				render()
			end,
		})
	end
	vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter", "FocusGained" }, {
		group = R.group,
		callback = function()
			if not R or not R.work or R.switching then
				return
			end
			local current_win = vim.api.nvim_get_current_win()
			if current_win == R.win and vim.api.nvim_get_current_buf() ~= R.work then
				-- Switching the review window to an unrelated buffer ends the review.
				local r = teardown()
				restore_window(r, current_win)
				close_left(r)
			elseif current_win == R.win or current_win == R.left then
				keys.map(R)
				vim.cmd("checktime " .. R.work)
				render()
			end
		end,
	})
	vim.api.nvim_create_autocmd({ "TextChanged", "InsertLeave", "BufWritePost" }, {
		group = R.group,
		callback = function(ev)
			if R and not R.switching and ev.buf == R.work then
				R.viewed[current().path] = nil
				render()
			end
		end,
	})
	vim.api.nvim_create_autocmd("ColorScheme", {
		group = R.group,
		callback = function()
			style.setup_hl()
			render()
		end,
	})
	vim.api.nvim_create_autocmd({ "WinLeave", "BufLeave" }, {
		group = R.group,
		callback = function()
			if R and vim.api.nvim_get_current_win() == R.win then
				keys.unmap(R)
			end
		end,
	})
	if left then
		vim.api.nvim_create_autocmd("BufWipeout", {
			group = R.group,
			buffer = buf,
			callback = close_later,
		})
	end
	if not left then
		vim.api.nvim_create_autocmd("WinScrolled", {
			group = R.group,
			callback = function()
				if not R or not vim.api.nvim_win_is_valid(R.win) or vim.api.nvim_win_get_buf(R.win) ~= R.work then
					return
				end
				if vim.api.nvim_win_call(R.win, vim.fn.winsaveview).leftcol ~= R.leftcol then
					inline.draw(R)
				end
			end,
		})
	end
	vim.api.nvim_create_autocmd("WinClosed", {
		group = R.group,
		pattern = left and { tostring(win), tostring(left) } or tostring(win),
		callback = function()
			if left then
				close_later()
			else
				teardown()
			end
		end,
	})
end

function M.open_current()
	local name = vim.api.nvim_buf_get_name(0)
	local path = name ~= "" and git.relative(name) or nil
	return M.open(path and { path = path } or nil)
end

function M.open(item)
	M.close()
	action_menu.setup_hl()
	style.setup_hl()
	local files = repo.changed_files()
	if #files == 0 then
		vim.notify("No changes to review")
		return false
	end
	local idx = 1
	for i, f in ipairs(files) do
		if item and f.path == item.path then
			idx = i
		end
	end
	-- An unused startup tab can host the review without leaving a blank tab behind.
	local buf = vim.api.nvim_get_current_buf()
	local windows = vim.tbl_filter(function(win)
		return vim.api.nvim_win_get_config(win).relative == ""
	end, vim.api.nvim_tabpage_list_wins(0))
	local empty = #windows == 1
		and vim.api.nvim_buf_get_name(buf) == ""
		and vim.bo[buf].buftype == ""
		and not vim.bo[buf].modified
		and vim.api.nvim_buf_line_count(buf) == 1
		and vim.api.nvim_get_current_line() == ""
	if not empty then
		vim.cmd("tabnew")
	end
	local win = vim.api.nvim_get_current_win()
	buf = vim.api.nvim_get_current_buf()
	local left
	if config.for_navigator("git").diff_mode ~= "inline" then
		vim.cmd("leftabove vsplit")
		left = vim.api.nvim_get_current_win()
	end
	R = {
		left = left,
		tab = vim.api.nvim_get_current_tabpage(),
		win = win,
		buf = left and buf or nil,
		files = files,
		idx = idx,
		viewed = {},
		rows = {},
		width = 2,
		group = vim.api.nvim_create_augroup("PulseGitReview", { clear = true }),
	}
	hide_tabline()
	prepare_windows(buf, win, left)
	R.render = render
	R.actions = keymaps()
	if left then
		for lhs, action in pairs(R.actions) do
			vim.keymap.set("n", lhs, action.run, { buffer = buf, nowait = true, desc = action.name })
		end
	end
	watch_events(buf, win, left)

	show(idx)
	return true
end

return M
