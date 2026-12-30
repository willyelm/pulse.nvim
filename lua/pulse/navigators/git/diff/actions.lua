-- Restore, stage and open. Each takes the session `r`.
local repo = require("pulse.navigators.git.diff.repo")
local hunk = require("pulse.navigators.git.diff.hunk")
local cursor = require("pulse.navigators.git.diff.cursor")
local style = require("pulse.navigators.git.diff.style")

local M = {}

function M.work_lines(r)
	local lines = vim.api.nvim_buf_get_lines(r.work, 0, -1, false)
	if
		#lines == 1
		and lines[1] == ""
		and (not vim.bo[r.work].endofline or (not vim.bo[r.work].modified and vim.fn.getfsize(r.files[r.idx].abs) == 0))
	then
		return {}
	end
	return lines
end

function M.save(r, command)
	local ok, err = pcall(vim.api.nvim_buf_call, r.work, function()
		vim.cmd(command or "update")
	end)
	if not ok and not command then
		vim.notify(tostring(err), vim.log.levels.ERROR)
	end
	return ok, err
end

-- False, after re-rendering, when the file or index changed under the diff.
local function fresh(r)
	local previous_entry, previous_tick = r.entry, r.tick
	vim.cmd("checktime " .. r.work)
	local entry = repo.index_entry(r.files[r.idx])
	if
		not entry
		or not previous_entry
		or entry.sha ~= previous_entry.sha
		or entry.mode ~= previous_entry.mode
		or vim.api.nvim_buf_get_changedtick(r.work) ~= previous_tick
	then
		r.render()
		vim.notify("Diff refreshed; select the change again")
		return false
	end
	return true
end

-- The changed row under the cursor, once the diff is known to be current.
local function selected_change(r)
	if not fresh(r) then
		return
	end
	local row = cursor.selected(r)
	if not row or not row.hunk then
		vim.notify("No hunk under cursor", vim.log.levels.WARN)
		return
	end
	return row
end

local function restore(r, line_only)
	local row = selected_change(r)
	if not row then
		return
	end
	local start, count, replacement = hunk.restore(r.old, row, line_only)
	local modified = vim.bo[r.work].modified
	vim.api.nvim_buf_set_lines(r.work, start, start + count, false, replacement)
	r.viewed[r.files[r.idx].path] = nil
	-- Preserve any other unsaved edits in the user's buffer.
	if not modified then
		M.save(r)
	end
	r.render()
end

function M.restore_hunk(r)
	restore(r, false)
end

function M.restore_line(r)
	restore(r, true)
end

function M.stage_hunk(r)
	local row = selected_change(r)
	if not row then
		return
	end
	local new = M.work_lines(r)
	local lines, at_end = hunk.stage(r.old, new, row.hunk)
	local eol = r.old_eol
	if at_end then
		eol = vim.bo[r.work].endofline
	end
	local ok, err = repo.write_index(r.files[r.idx].path, r.entry.mode, lines, eol)
	if not ok then
		vim.notify(err, vim.log.levels.ERROR)
		return
	end
	r.render()
end

function M.stage_file(r)
	if not M.save(r) then
		return
	end
	local path = r.files[r.idx].path
	local ok, err = repo.add(path)
	if not ok then
		vim.notify(err, vim.log.levels.ERROR)
		return
	end
	r.viewed[path] = true
	r.render()
end

function M.edit(r)
	local row = cursor.selected(r)
	local line = row and (row.new or math.max(1, row.hunk[3])) or 1
	vim.cmd("tab split")
	vim.bo[r.work].buflisted = true
	vim.api.nvim_win_set_buf(0, r.work)
	-- The split copied the pane's options, diff mode included.
	style.restore(vim.api.nvim_get_current_win(), r.window_options)
	vim.api.nvim_win_set_cursor(0, { math.min(line, vim.api.nvim_buf_line_count(r.work)), 0 })
end

return M
