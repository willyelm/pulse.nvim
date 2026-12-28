local config = require("pulse.config")
local navigator = require("pulse.pulse")
local panel = require("pulse.panel_menu")
local context = require("pulse.context")

local M = {}

local function registry()
	return config.registry()
end

function M.make_matcher(query, opts)
	opts = opts or {}
	local needle = tostring(query or "")
	if opts.trim then needle = vim.trim(needle) end
	local ignore_case = opts.ignore_case ~= false
	if ignore_case then needle = string.lower(needle) end
	local plain = opts.plain ~= false
	local empty = needle == ""
	return function(haystack)
		if empty then return true end
		local h = tostring(haystack or "")
		if ignore_case then h = string.lower(h) end
		return string.find(h, needle, 1, plain) ~= nil
	end, needle
end

function M.filetype_for(path)
	local ft = vim.filetype.match({ filename = path or "" })
	if ft and ft ~= "" then return ft end
	ft = vim.fn.fnamemodify(path or "", ":e")
	return (ft ~= "" and ft) or "file"
end

local function open_panel(initial_prompt, extra_opts, initial_panel)
	navigator.open(vim.tbl_deep_extend("force", config.options, extra_opts or {}, {
		initial_prompt = initial_prompt,
		initial_panel = initial_panel,
	}))
end

local function pulse_command(opts)
	local name = (opts and opts.args and opts.args ~= "") and opts.args or nil
	if not name then
		navigator.toggle(config.options)
		return
	end

	-- Not a panel: opens the git review tab (staged vs working copy) on the current file.
	if name == "git_review" then
		require("pulse.navigators.git.diff").open_current()
		return
	end

	local mode_name, panel_name = config.find_by_command(name)
	local mod = registry()[mode_name]
	if not mod then
		vim.notify("Pulse: unknown navigator '" .. tostring(name) .. "'", vim.log.levels.ERROR)
		return
	end
	local next_prompt = config.switch_prompt(navigator.get_prompt() or "", mode_name)

	-- Decide by what the target panel needs, not session visibility.
	local target_entry = panel.default_panel(mod.panels, panel_name)
	local extra_opts = {}
	if vim.tbl_contains(panel.panel_contexts(target_entry), "workspace") then
		extra_opts.clear_context = true
	else
		extra_opts.context = context.from_buffer()
	end
	open_panel(next_prompt, extra_opts, panel_name)
end

--- vim.ui.select() in Pulse (`ui_select = true`).
function M.select(items, opts, on_choice)
	if not (items and #items > 0) then
		vim.schedule(function()
			on_choice(nil, nil)
		end)
		return
	end
	open_panel("", { context = context.select(items, opts, on_choice), initial_panel = "select" })
end

function M.setup(opts)
	config.setup(opts)
	require("pulse.action_menu").setup()

	local completions = {}
	for mode_name, navigator_module in pairs(registry()) do
		if mode_name == "select" then
			goto continue
		end
		completions[#completions + 1] = mode_name
		if navigator_module.panels then
			for _, entry in ipairs(navigator_module.panels) do
				-- A panel only reachable from inside a navigator (live grep's replace) isn't a command.
				if not vim.tbl_contains(panel.panel_contexts(entry), "replace") then
					completions[#completions + 1] = entry.name
				end
			end
		end
		::continue::
	end
	if registry().git then
		completions[#completions + 1] = "git_review"
	end
	table.sort(completions)
	completions = vim.fn.uniq(completions)

	pcall(vim.api.nvim_del_user_command, "Pulse")
	vim.api.nvim_create_user_command("Pulse", pulse_command, {
		nargs = "?",
		complete = function(arglead)
			return vim.tbl_filter(function(name) return vim.startswith(name, arglead) end, completions)
		end,
	})

	if config.options.ui_select then
		vim.ui.select = M.select
	end
	if config.options.cmdline then
		-- Typed ":" only; mappings, macros and visual ranges keep the native cmdline.
		vim.keymap.set("n", ":", function() open_panel(":") end, { desc = "Pulse commands" })
	end
	local files = registry().files
	if files and type(files.setup_directory_hijack) == "function" then
		files.setup_directory_hijack({
			is_enabled = function()
				return config.for_navigator("files").open_on_directory == true
			end,
			open = function(path)
				open_panel(config.switch_prompt("", "files"), { cwd = path, fullscreen = true })
			end,
		})
	end
end

return M
