-- The working file is the user's own buffer, so review keys are mapped only while it has focus here.
local M = {}

function M.unmap(r)
	local maps = r.work_maps
	r.work_maps = nil
	if not maps or not vim.api.nvim_buf_is_valid(r.work) then
		return
	end
	vim.api.nvim_buf_call(r.work, function()
		for key, entry in pairs(maps) do
			if vim.fn.maparg(key, "n", false, true).callback == entry.callback then
				vim.keymap.del("n", key, { buffer = r.work })
				if entry.previous.buffer == 1 then
					vim.fn.mapset("n", false, entry.previous)
				end
			end
		end
	end)
end

function M.map(r)
	if r.work_maps or vim.api.nvim_get_current_win() ~= r.win or vim.api.nvim_get_current_buf() ~= r.work then
		return
	end
	r.work_maps = {}
	for key, action in pairs(r.actions) do
		if key ~= "<CR>" then
			local previous = vim.fn.maparg(key, "n", false, true)
			vim.keymap.set("n", key, action.run, { buffer = r.work, nowait = true, desc = action.name })
			r.work_maps[key] = { callback = action.run, previous = previous }
		end
	end
end

return M
