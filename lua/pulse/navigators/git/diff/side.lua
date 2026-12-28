-- Side-by-side layout: the staged content on the left, in native diff mode.
local style = require("pulse.navigators.git.diff.style")
local cursor = require("pulse.navigators.git.diff.cursor")

local M = {}

local function style_pane(r, win, left, enabled)
	if enabled and not vim.wo[win].diff then
		vim.api.nvim_win_call(win, function()
			vim.cmd("diffthis")
		end)
		vim.wo[win].foldenable = false
	elseif not enabled and vim.wo[win].diff then
		style.diffoff(win)
	end
	-- After diffthis, which sets its own fold column.
	local wo = style.base(win)
	wo.fillchars = "diff:╱,eob: "
	wo.numberwidth = math.min(20, r.width + 5)
	wo.statuscolumn = style.column
	local band = left and "PulseReviewDelete" or "PulseReviewAdd"
	local text = left and "PulseReviewTextDelete" or "PulseReviewTextAdd"
	wo.winhighlight = table.concat(
		{ "DiffAdd:" .. band, "DiffChange:" .. band, "DiffText:" .. text, "DiffTextAdd:" .. text, "DiffDelete:NonText" },
		","
	)
end

function M.render(r, old, lines, editable, focus, first)
	local staged = editable and old or lines
	if not vim.deep_equal(r.staged_lines, staged) then
		vim.bo[r.buf].modifiable = true
		vim.api.nvim_buf_set_lines(r.buf, 0, -1, false, staged)
		vim.bo[r.buf].modifiable = false
		vim.bo[r.buf].modified = false
		r.staged_lines = staged
	end
	style_pane(r, r.left, true, editable)
	style_pane(r, r.win, false, editable)
	if editable then
		vim.api.nvim_win_call(r.win, function()
			vim.cmd("diffupdate")
		end)
	end
	if focus then
		vim.api.nvim_set_current_win(r.win)
		if first then
			cursor.focus(r, first, r.win)
		else
			vim.api.nvim_win_set_cursor(r.win, { 1, 0 })
		end
	end
end

return M
