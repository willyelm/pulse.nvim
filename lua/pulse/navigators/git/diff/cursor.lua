-- Moving between buffer lines and diff rows.
local M = {}

function M.deletion_anchor(r, hunk)
	return math.max(1, math.min(hunk[3] + (hunk[4] == 0 and 1 or 0), vim.api.nvim_buf_line_count(r.work)))
end

function M.row_index(r, win, line)
	if not r.left and r.anchors and r.anchors[line] then
		return r.anchors[line]
	end
	local by_line = win == r.left and r.by_old or r.by_new
	return by_line and by_line[line]
end

-- Builds the line-to-row lookups; returns the first changed row.
function M.index(r)
	r.by_old, r.by_new, r.anchors = {}, {}, {}
	local first
	for i, row in ipairs(r.rows) do
		if row.old then
			r.by_old[row.old] = i
		end
		if row.new then
			r.by_new[row.new] = i
		end
		if row.hunk then
			first = first or i
			if not r.left and row.sign == "-" and row.hunk[4] == 0 then
				local anchor = M.deletion_anchor(r, row.hunk)
				r.anchors[anchor] = r.anchors[anchor] or i
			end
		end
	end
	return first
end

function M.reveal_deleted(r)
	if not r.deleted_above then
		return
	end
	vim.api.nvim_win_call(r.win, function()
		local saved = vim.fn.winsaveview()
		local count = r.deleted_above[saved.topline]
		if count and saved.lnum == saved.topline then
			saved.topfill = math.min(count, math.max(0, vim.fn.getwininfo(r.win)[1].height - 1))
			vim.fn.winrestview(saved)
		end
	end)
end

-- Move to a changed row on the current side when possible. A pure insertion
-- or deletion may only have a real cursor position in the other pane.
function M.focus(r, index, win)
	local row = r.rows[index]
	if not r.left then
		if row then
			vim.api.nvim_win_set_cursor(r.win, { row.new or M.deletion_anchor(r, row.hunk), 0 })
			M.reveal_deleted(r)
		end
		return
	end
	if not row then
		return
	end
	win = win == r.left and r.left or r.win
	local field = win == r.left and "old" or "new"
	local hunk, first = row.hunk, row
	while row and not row[field] and row.hunk == hunk do
		index = index + 1
		row = r.rows[index]
	end
	if not row or row.hunk ~= hunk then
		win = win == r.left and r.win or r.left
		field = win == r.left and "old" or "new"
		row = first
	end
	if row and row[field] then
		vim.api.nvim_set_current_win(win)
		vim.api.nvim_win_set_cursor(win, { row[field], 0 })
	end
end

function M.selected(r)
	local win = vim.api.nvim_get_current_win()
	if win ~= r.win and win ~= r.left then
		return
	end
	if win == r.win and vim.api.nvim_get_current_buf() ~= r.work then
		return
	end
	local index = M.row_index(r, win, vim.api.nvim_win_get_cursor(win)[1])
	return index and r.rows[index]
end

function M.jump(r, direction)
	local win = vim.api.nvim_get_current_win()
	local start = M.row_index(r, win, vim.api.nvim_win_get_cursor(win)[1]) or 1
	local hunk = r.rows[start] and r.rows[start].hunk
	if direction < 0 and hunk then
		local first = start
		while first > 1 and r.rows[first - 1].hunk == hunk do
			first = first - 1
		end
		-- In side mode the first visible row can follow removed rows in the
		-- combined model. Do not jump to the same cursor position repeatedly.
		local field = win == r.left and "old" or "new"
		for i = first, start - 1 do
			if r.rows[i][field] then
				M.focus(r, first, win)
				return
			end
		end
		start = first
	end
	for i = start + direction, direction > 0 and #r.rows or 1, direction do
		local row = r.rows[i]
		if row.hunk and row.hunk ~= hunk then
			while i > 1 and r.rows[i - 1].hunk == row.hunk do
				i = i - 1
			end
			M.focus(r, i, win)
			return
		end
	end
end

return M
