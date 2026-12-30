-- How the diff looks: highlights, window options, gutter and header.
local diff = require("pulse.ui.diff")
local action_menu = require("pulse.action_menu")

local M = {}

-- The 'statuscolumn' value of either layout.
M.column = "%!v:lua.require'pulse.navigators.git.diff'.statuscolumn()"

function M.setup_hl()
	local c = diff.groups()
	-- Keep the syntax foreground when a theme supplies a foreground for DiffAdd/Delete.
	for name, from in pairs({
		PulseReviewAdd = c.add,
		PulseReviewDelete = c.delete,
		PulseReviewTextAdd = c.num_add,
		PulseReviewTextDelete = c.num_delete,
	}) do
		local bg = vim.api.nvim_get_hl(0, { name = from, link = false }).bg
		if name:find("Text") and (not bg or from == c.add or from == c.delete) then
			bg = vim.api.nvim_get_hl(0, { name = "DiffText", link = false }).bg
		end
		vim.api.nvim_set_hl(0, name, bg and { bg = bg } or { link = from })
	end
	-- The number block keeps its stronger background. Signs and spacing use
	-- the line background, and the old numbers have a quieter foreground.
	local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
	local base = normal.bg
		or vim.api.nvim_get_color_by_name(vim.o.background == "dark" and "NvimDarkGrey2" or "NvimLightGrey2")
	for name, from in pairs({
		PulseReviewOldNumber = "LineNr",
		PulseReviewOldNumberAdd = c.num_add,
		PulseReviewOldNumberDelete = c.num_delete,
	}) do
		local hl = vim.api.nvim_get_hl(0, { name = from, link = false })
		local fg, bg = hl.fg or normal.fg, hl.bg or base
		if fg and bg then
			local muted = 0
			for shift = 16, 0, -8 do
				local f, b = math.floor(fg / 2 ^ shift) % 256, math.floor(bg / 2 ^ shift) % 256
				muted = muted * 256 + math.floor(b + (f - b) * 0.65 + 0.5)
			end
			vim.api.nvim_set_hl(0, name, { fg = muted, bg = hl.bg })
		else
			vim.api.nvim_set_hl(0, name, { link = from })
		end
	end
	for name, groups in pairs({
		PulseReviewSignAdd = { "DiagnosticOk", c.add },
		PulseReviewSignDelete = { "DiagnosticError", c.delete },
	}) do
		local fg = vim.api.nvim_get_hl(0, { name = groups[1], link = false }).fg
		local bg = vim.api.nvim_get_hl(0, { name = groups[2], link = false }).bg
		vim.api.nvim_set_hl(0, name, { fg = fg, bg = bg })
	end
end

function M.diffoff(win)
	vim.api.nvim_win_call(win, function()
		vim.cmd("diffoff")
	end)
end

-- Puts back the options a window had before the diff styled it.
function M.restore(win, options)
	if not win or not vim.api.nvim_win_is_valid(win) then
		return
	end
	if vim.wo[win].diff then
		M.diffoff(win)
	end
	for name, value in pairs(options) do
		vim.wo[win][name] = value
	end
end

-- Options both panes and the inline view share.
function M.base(win)
	local wo = vim.wo[win]
	wo.number, wo.relativenumber, wo.wrap = true, false, false
	wo.signcolumn, wo.foldcolumn = "no", "0"
	wo.cursorline, wo.cursorlineopt = true, "number"
	return wo
end

function M.gutter(r, row, side, line)
	local c = diff.groups()
	local sign = row and row.sign or " "
	local sign_hl = sign == "+" and "PulseReviewSignAdd" or sign == "-" and "PulseReviewSignDelete" or "LineNr"
	local num_hl = sign == "+" and c.num_add or sign == "-" and c.num_delete or "LineNr"
	local old_hl = sign == "+" and "PulseReviewOldNumberAdd"
		or sign == "-" and "PulseReviewOldNumberDelete"
		or "PulseReviewOldNumber"
	local line_hl = sign == "+" and "PulseReviewAdd" or sign == "-" and "PulseReviewDelete" or "Normal"
	local w = r.width
	local chunks
	if side then
		chunks = { { string.format(" %" .. w .. "d ", line), side == "old" and old_hl or num_hl } }
	else
		chunks = {
			{ string.format(" %" .. w .. "s ", row and row.old or ""), old_hl },
			{ string.format("%" .. w .. "s ", row and (row.new or "") or line), num_hl },
		}
	end
	vim.list_extend(chunks, { { " ", line_hl }, { sign, sign_hl }, { " ", line_hl } })
	return chunks
end

-- The statuscolumn of either pane; `left` marks the staged side.
function M.statuscolumn(r)
	if vim.v.virtnum ~= 0 then
		return ""
	end
	local win, line = vim.g.statusline_winid, vim.v.lnum
	local side = r.left and (win == r.left and "old" or "new") or nil
	local map = side == "old" and r.by_old or r.by_new
	local row = map and r.rows[map[line]] or nil
	local parts = {}
	for _, chunk in ipairs(M.gutter(r, row, side, line)) do
		parts[#parts + 1] = "%#" .. chunk[2] .. "#" .. chunk[1]
	end
	return table.concat(parts)
end

local function header_action(key, label, handler)
	local parts = action_menu.parts({ key = key, label = label })
	local text = {}
	for _, part in ipairs(parts) do
		text[#text + 1] = "%#" .. part[2] .. "#" .. part[1]:gsub("%%", "%%%%")
	end
	return string.format("%%@v:lua.require'pulse.navigators.git.diff'.%s@%s%%T", handler, table.concat(text))
end

function M.winbar(r)
	local f = r.files[r.idx]
	if not f then
		return
	end
	if r.left and vim.api.nvim_win_is_valid(r.left) then
		vim.wo[r.left].winbar = "%#Comment# Staged"
	end
	local actions = {
		header_action("do", "restore", "restore_hunk"),
		header_action("dp", "stage", "stage_hunk"),
	}
	if r.idx > 1 then
		actions[#actions + 1] = header_action("[f", "prev", "previous_file")
	end
	if r.idx < #r.files then
		actions[#actions + 1] = header_action("]f", "next", "next_file")
	end
	vim.wo[r.win].winbar = string.format(
		"%%#Title# %s%s %%=%%#Comment#%d/%d  %s ",
		r.viewed[f.path] and "✓ " or "",
		f.path:gsub("%%", "%%%%"),
		r.idx,
		#r.files,
		table.concat(actions, "  ")
	)
end

return M
