local M = {}
local nav = require("pulse.navigators.util")
local view = require("pulse.panel_view")
local context = require("pulse.context")

M.name = "fuzzy_search"
M.icon = "󱉶"
M.actions = nav.jump_actions()
M.panels = {
	{ start = "?", name = "fuzzy_search", label = "Fuzzy Search", contexts = { "buffer" } },
}

M.view = true

function M.view_item(item)
	return view.file_snippet(item.path or item.filename, item.lnum, item.query, item.match_cols)
end

local MAX_RESULTS = 400

local function refresh_lines(state)
	local bufnr = state.bufnr
	if not (bufnr and vim.api.nvim_buf_is_valid(bufnr)) then
		state.lines = {}
		state.line_count = 0
		state.filename = ""
		state.tick = 0
		return
	end

	local tick = vim.api.nvim_buf_get_changedtick(bufnr)
	if tick == state.tick then
		return
	end

	state.tick = tick
	state.lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
	state.line_count = #state.lines
	state.filename = vim.api.nvim_buf_get_name(bufnr)
end

-- 0-based char positions -> 1-based inclusive byte spans.
local function byte_spans(line, positions)
	local spans = {}
	for _, pos in ipairs(positions) do
		local first = vim.fn.byteidx(line, pos)
		local next_char = vim.fn.byteidx(line, pos + 1)
		spans[#spans + 1] = { first + 1, (next_char > first and next_char or first + 1) }
	end
	return spans
end

function M.init(ctx)
	local bufnr = context.resolve_bufnr(ctx)
	if not bufnr then
		return {
			bufnr = nil,
			filename = "",
			lines = {},
			line_count = 0,
			tick = -1,
			input_context = nil,
		}
	end
	pcall(vim.fn.bufload, bufnr)
	return {
		bufnr = bufnr,
		filename = vim.api.nvim_buf_get_name(bufnr),
		lines = {},
		line_count = 0,
		tick = -1,
		input_context = context.input_context(ctx, bufnr),
	}
end

function M.input_context(state)
	return state and state.input_context or nil
end

function M.items(state, query)
	refresh_lines(state)
	local q = vim.trim(query or "")
	if q == "" then
		return {}
	end
	local entries = {}
	for i, line in ipairs(state.lines or {}) do
		entries[i] = { text = line, lnum = i }
	end
	local matches, positions = unpack(vim.fn.matchfuzzypos(entries, q, { key = "text", limit = MAX_RESULTS }))

	local out = {}
	for i, entry in ipairs(matches) do
		local line = entry.text
		local spans = byte_spans(line, positions[i])
		out[i] = {
			kind = "fuzzy_search",
			filename = state.filename,
			path = state.filename,
			lnum = entry.lnum,
			col = spans[1] and spans[1][1] or 1,
			text = line,
			leading = #(line:match("^%s*") or ""),
			query = q,
			match_cols = spans,
		}
	end
	return out
end

function M.total_count(state)
	refresh_lines(state)
	return state.line_count or 0
end

return M
