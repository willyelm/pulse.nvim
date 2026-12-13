local M = {}

M.name = "select"
M.icon = "󰒅"
M.panels = {
	{ start = "", name = "select", label = "Select", contexts = { "select" } },
}
M.view = false

M.actions = {
	{
		key = "<CR>",
		name = "select",
		when = function(ctx)
			return ctx and ctx.item ~= nil
		end,
		run = function(ctx)
			local scope, item = ctx.item.scope, ctx.item
			scope.done = true
			ctx.close()
			vim.schedule(function()
				scope.on_choice(item.value, item.idx)
			end)
			return false
		end,
	},
}

function M.init(ctx)
	local scope = ctx and ctx.context
	local entries, labels = {}, {}
	if scope and scope.kind == "select" then
		local format = scope.format_item or tostring
		for idx, value in ipairs(scope.items or {}) do
			local label = tostring(format(value)):gsub("\n", " ")
			entries[idx] = { kind = "select", label = label, value = value, idx = idx, scope = scope }
			labels[idx] = { label = label, idx = idx }
		end
	end
	-- matchfuzzypos() copies its list, so match on light labels.
	return { entries = entries, labels = labels, scope = scope }
end

function M.input_context(state)
	return state and state.scope or nil
end

function M.items(state, query)
	local q = vim.trim(query or "")
	if q == "" then
		return state.entries
	end
	-- Map back by idx so the caller gets its own item.
	local matches, positions = unpack(vim.fn.matchfuzzypos(state.labels, q, { key = "label" }))
	local out = {}
	for i, match in ipairs(matches) do
		local entry = state.entries[match.idx]
		local spans = {}
		for _, pos in ipairs(positions[i]) do
			local first = vim.fn.byteidx(entry.label, pos)
			local after = vim.fn.byteidx(entry.label, pos + 1)
			spans[#spans + 1] = { first, after > first and after or first + 1 }
		end
		out[i] = vim.tbl_extend("force", entry, { matches = spans })
	end
	return out
end

function M.total_count(state)
	return #state.entries
end

return M
