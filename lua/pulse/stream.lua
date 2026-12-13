local async = vim.async

local M = {}

local BATCH = 200

--- Streams stdout lines to on_lines (return false to stop). Run inside a vim.async task.
---@param cmd string[]
---@param on_lines fun(lines: string[]): boolean?
---@return integer?
function M.lines(cmd, on_lines)
	local queue, partial, code, eof, wake = {}, "", nil, false, nil
	local function resume()
		local w = wake
		wake = nil
		if w then
			w()
		end
	end

	local started, proc = pcall(vim.system, cmd, {
		text = true,
		stdout = function(_, data)
			if data then
				local parts = vim.split(partial .. data, "\n", { plain = true })
				partial = table.remove(parts)
				vim.list_extend(queue, parts)
			else
				if partial ~= "" then
					queue[#queue + 1] = partial
					partial = ""
				end
				eof = true
			end
			resume()
		end,
	}, function(result)
		code = result.code
		resume()
	end)
	if not started then
		return nil
	end

	local ok, err = pcall(function()
		while true do
			if #queue == 0 then
				-- Exit can arrive before stdout drains.
				if code and eof then
					return
				end
				-- Return no closable: await would close the pipes.
				async.await(function(callback)
					wake = callback
				end)
			end
			async.await(vim.schedule)
			local batch = vim.list_slice(queue, 1, BATCH)
			queue = vim.list_slice(queue, BATCH + 1)
			if #batch > 0 and on_lines(batch) == false then
				proc:kill("sigterm")
				return
			end
		end
	end)
	if not ok then
		proc:kill("sigterm")
		error(err, 0)
	end
	return code
end

return M
