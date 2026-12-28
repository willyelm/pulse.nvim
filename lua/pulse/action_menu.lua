local M = {}
local window = require("pulse.ui.window")

local function friendly_key(lhs)
	lhs = tostring(lhs or "")
	local named = {
		["<CR>"] = "enter",
		["<Tab>"] = "tab",
		["<Esc>"] = "esc",
		["<Left>"] = "left",
		["<Right>"] = "right",
		["<Up>"] = "up",
		["<Down>"] = "down",
	}
	if named[lhs] then
		return named[lhs]
	end
	local ctrl = lhs:match("^<C%-(.)>$")
	if ctrl then
		return "ctrl+" .. string.lower(ctrl)
	end
	return lhs:gsub("[<>]", ""):lower()
end

function M.setup_hl()
	local key = vim.api.nvim_get_hl(0, { name = "Special", link = false })
	local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
	vim.api.nvim_set_hl(0, "PulseActionKey", {
		fg = key.fg or normal.fg,
		ctermfg = key.ctermfg or normal.ctermfg,
		bold = true,
		default = true,
	})
	vim.api.nvim_set_hl(0, "PulseActionLabel", {
		fg = normal.fg,
		ctermfg = normal.ctermfg,
		default = true,
	})
end

function M.setup()
	M.setup_hl()
	local group = vim.api.nvim_create_augroup("PulseActionHighlights", { clear = true })
	vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = M.setup_hl })
end

-- All action surfaces use the same key and label text and highlights.
function M.parts(entry)
	return {
		{ friendly_key(entry.key), "PulseActionKey" },
		{ " " .. string.lower(tostring(entry.label or "")), "PulseActionLabel" },
	}
end

function M.build_line(entries)
	local chunks, spans, text_width = {}, {}, 0
	for _, entry in ipairs(entries or {}) do
		if #chunks > 0 then
			chunks[#chunks + 1] = "  "
			text_width = text_width + 2
		end
		for _, part in ipairs(M.parts(entry)) do
			chunks[#chunks + 1] = part[1]
			spans[#spans + 1] = { hl = part[2], start_col = text_width, end_col = text_width + #part[1] }
			text_width = text_width + #part[1]
		end
	end
	return table.concat(chunks), spans
end

function M.render(target, ns, labels, active_actions, ordered_keys)
	if not (target and target.buf and vim.api.nvim_buf_is_valid(target.buf)) then
		return
	end

	local entries = {}
	for i = #(ordered_keys or {}), 1, -1 do
		local lhs = ordered_keys[i]
		local run = active_actions and active_actions[lhs]
		local label = labels and labels[lhs]
		if type(run) == "function" and type(label) == "string" and label ~= "" then
			entries[#entries + 1] = { key = lhs, label = label }
		end
	end
	local full_line, spans = M.build_line(entries)

	local width = (target.win and vim.api.nvim_win_is_valid(target.win)) and vim.api.nvim_win_get_width(target.win)
		or #full_line
	local inner_width = math.max(width - 2, 0)
	local offset = math.max(#full_line - inner_width, 0)
	local line = offset > 0 and full_line:sub(offset + 1) or full_line
	local left_pad = math.max(inner_width - vim.fn.strdisplaywidth(line), 0)
	window.set_lines(target.buf, {
		" " .. string.rep(" ", left_pad) .. line .. string.rep(" ", math.max(inner_width - left_pad - #line, 0)) .. " ",
	}, { retry = true })
	vim.api.nvim_buf_clear_namespace(target.buf, ns, 0, -1)
	for _, span in ipairs(spans) do
		local start_col = math.max(span.start_col, offset)
		local end_col = math.min(span.end_col, offset + #line)
		if start_col < end_col then
			pcall(vim.api.nvim_buf_set_extmark, target.buf, ns, 0, 1 + left_pad + (start_col - offset), {
				end_row = 0,
				end_col = 1 + left_pad + (end_col - offset),
				hl_group = span.hl,
			})
		end
	end
end

return M
