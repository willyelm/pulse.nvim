-- Inline layout: removed lines are virtual rows inside the working buffer.
local hunk = require("pulse.navigators.git.diff.hunk")
local style = require("pulse.navigators.git.diff.style")
local cursor = require("pulse.navigators.git.diff.cursor")

local M = {}
local ns = vim.api.nvim_create_namespace("pulse_git_review")

-- Drops the first `skip` display columns. Tabs become spaces, measured from the start of the text.
local function clip(chunks, skip, tabstop)
	local out, col = {}, 0
	for _, chunk in ipairs(chunks) do
		local kept = {}
		for _, char in ipairs(vim.fn.split(chunk[1], "\\zs")) do
			local width = char == "\t" and tabstop - col % tabstop or vim.fn.strdisplaywidth(char)
			if col >= skip then
				kept[#kept + 1] = char == "\t" and string.rep(" ", width) or char
			elseif col + width > skip then
				kept[#kept + 1] = string.rep(" ", col + width - skip)
			end
			col = col + width
		end
		out[#out + 1] = { table.concat(kept), chunk[2] }
	end
	return out
end

-- Virtual lines don't scroll sideways on their own, so their text is clipped to the window's offset.
function M.draw(r)
	r.leftcol = vim.api.nvim_win_call(r.win, vim.fn.winsaveview).leftcol
	for _, block in ipairs(r.blocks) do
		local lines = {}
		for i, line in ipairs(block.lines) do
			lines[i] = vim.list_extend(vim.list_slice(line.gutter), clip(line.text, r.leftcol, vim.bo[r.work].tabstop))
		end
		local mark = block.id and vim.api.nvim_buf_get_extmark_by_id(r.work, ns, block.id, {})
		block.id = vim.api.nvim_buf_set_extmark(r.work, ns, mark and mark[1] or block.anchor - 1, 0, {
			id = block.id,
			virt_lines = lines,
			virt_lines_above = block.above,
			virt_lines_leftcol = true,
			undo_restore = false,
		})
	end
end

-- Display removed lines as virtual rows in the real working buffer. The
-- namespace is window-scoped so other views of that file retain their layout.
function M.render(r, old, new, focus, first)
	local buf, win = r.work, r.win
	vim.api.nvim__ns_set(ns, { wins = { win } })
	vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	local deletions = {}
	r.deleted_above = {}
	for _, row in ipairs(r.rows) do
		if row.hunk then
			local h = row.hunk
			if row.sign == "-" then
				local anchor = cursor.deletion_anchor(r, h)
				local above = h[4] > 0 or h[3] < #new or #new == 0
				local group_key = tostring(anchor) .. tostring(above)
				local block = deletions[group_key] or { anchor = anchor, above = above, lines = {} }
				deletions[group_key] = block
				local text = {}
				local other = row.old - h[1] < h[4] and new[h[3] + row.old - h[1]] or nil
				local start_col, end_col
				if other then
					start_col, end_col = hunk.changed_columns(row.text, other)
				end
				if start_col then
					vim.list_extend(text, {
						{ row.text:sub(1, start_col), "PulseReviewDelete" },
						{ row.text:sub(start_col + 1, end_col), "PulseReviewTextDelete" },
						{ row.text:sub(end_col + 1), "PulseReviewDelete" },
					})
				else
					text[#text + 1] = { row.text, "PulseReviewDelete" }
				end
				text[#text + 1] = { "", "PulseReviewDelete" }
				block.lines[#block.lines + 1] = { gutter = style.gutter(r, row), text = text }
			else
				vim.api.nvim_buf_set_extmark(
					buf,
					ns,
					row.new - 1,
					0,
					{ line_hl_group = "PulseReviewAdd", priority = 20, undo_restore = false }
				)
				local other = row.new - h[3] < h[2] and old[h[1] + row.new - h[3]] or nil
				local start_col, end_col
				if other then
					start_col, end_col = hunk.changed_columns(row.text, other)
				end
				if start_col then
					vim.api.nvim_buf_set_extmark(
						buf,
						ns,
						row.new - 1,
						start_col,
						{ end_col = end_col, hl_group = "PulseReviewTextAdd", priority = 110, undo_restore = false }
					)
				end
			end
		end
	end
	r.blocks = vim.tbl_values(deletions)
	for _, block in ipairs(r.blocks) do
		if block.above then
			r.deleted_above[block.anchor] = #block.lines
		end
	end
	M.draw(r)
	-- Loading the file restores its own sign and fold columns, which would push its lines right.
	local wo = style.base(win)
	wo.numberwidth = math.min(20, r.width * 2 + 6)
	wo.statuscolumn = style.column
	if focus then
		if first then
			cursor.focus(r, first, win)
		else
			vim.api.nvim_win_set_cursor(win, { 1, 0 })
		end
		vim.api.nvim_win_call(win, function()
			vim.cmd("normal! zz")
		end)
	end
	-- Placing the cursor above may have scrolled the window sideways.
	if vim.api.nvim_win_call(win, vim.fn.winsaveview).leftcol ~= r.leftcol then
		M.draw(r)
	end
	cursor.reveal_deleted(r)
end

function M.clear(buf)
	vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
end

return M
