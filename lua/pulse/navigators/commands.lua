local M = {}
local execute

M.name = "commands"
M.icon = ""
M.actions = {
	{
		key = "<CR>",
		name = "run",
		run = function(ctx)
			M.on_submit(ctx)
			return false
		end,
	},
	{
		key = "<Tab>",
		name = "fill",
		when = function(ctx)
			return ctx and ctx.has_selection and ctx.item ~= nil and ctx.input ~= nil
		end,
		run = function(ctx)
			M.on_tab(ctx)
			return true
		end,
	},
}

M.view = false
M.allow_empty_selection = true
M.panels = {
	{ start = ":", name = "commands", label = "Commands", contexts = { "workspace" } },
}

local function format_cmd_error(err)
	local msg = tostring(err or "")
	local vim_err = msg:match("Vim%b():(.+)$")
	if vim_err and vim_err ~= "" then
		return vim.trim(vim_err)
	end
	local exec_err = msg:match("nvim_exec2%(%), line %d+:%s*(.+)$")
	if exec_err and exec_err ~= "" then
		return vim.trim(exec_err)
	end
	return msg
end

execute = function(item)
	local ex = vim.trim((item and item.command) or ""):gsub("^:", "")
	if ex == "" then
		return false
	end
	vim.fn.histadd(":", ex)
	vim.schedule(function()
		local ok, err = pcall(function()
			vim.cmd(ex)
		end)
		if not ok then
			vim.notify(format_cmd_error(err), vim.log.levels.ERROR)
		end
	end)
	return true
end

function M.on_submit(ctx)
	-- Like the native cmdline: a row you moved to runs, otherwise what you typed.
	local raw = (ctx.item and ctx.item.command) or (ctx.input and ctx.input:get_value()) or ctx.query or ""
	raw = vim.trim(tostring(raw)):gsub("^:", "")
	if vim.trim(tostring(raw)) == "" then
		return
	end
	ctx.set_query((ctx.panel and ctx.panel.start) or "")
	ctx.close()
	execute({ command = raw })
end

function M.on_tab(ctx)
	if not (ctx and ctx.item and ctx.input) then
		return
	end
	local cmd = tostring(ctx.item.command or ""):gsub("^:", "")
	ctx.set_query((ctx.panel and ctx.panel.start or "") .. cmd)
	ctx.refresh()
	ctx.focus()
end

function M.init(ctx)
	local history = {}
	local seen = {}
	local last = vim.fn.histnr(":")
	for i = last, math.max(1, last - 250), -1 do
		local cmd = vim.fn.histget(":", i)
		if cmd ~= "" and not seen[cmd] then
			seen[cmd] = true
			history[#history + 1] = cmd
		end
	end

	local commands = {}
	seen = {}
	for _, cmd in ipairs(vim.fn.getcompletion("", "command")) do
		if cmd ~= "" and not seen[cmd] then
			seen[cmd] = true
			commands[#commands + 1] = cmd
		end
	end
	table.sort(commands)

	return { history = history, commands = commands }
end

local MAX_ARGS = 500

-- Past the command name, use the native cmdline completion for the argument.
local function argument_items(query)
	local base = query:match("^(.*%s)")
	local ok, words = pcall(vim.fn.getcompletion, query, "cmdline")
	if not ok then
		return {}
	end
	local items = {}
	for i = 1, math.min(#words, MAX_ARGS) do
		items[i] = { kind = "command", command = base .. words[i] }
	end
	return items
end

function M.items(state, query)
	query = query or ""
	if query:find("^%S+%s") then
		return argument_items(query)
	end
	local pulse = require("pulse")
	local match = pulse.make_matcher(query, { ignore_case = true, plain = true })
	local items, seen = {}, {}
	local show_history = query == ""

	if show_history then
		for _, cmd in ipairs(state.history) do
			if match(cmd) then
				seen[cmd] = true
				items[#items + 1] = { kind = "command", command = cmd }
			end
		end
	end

	for _, cmd in ipairs(state.commands) do
		if not seen[cmd] and match(cmd) then
			items[#items + 1] = { kind = "command", command = cmd }
		end
	end

	return items
end

function M.execute(cmd)
	return execute({ command = cmd })
end

return M
