-- What the diff reads from and writes to git.
local git = require("pulse.navigators.git.cmd")
local util = require("pulse.navigators.git.util")
local view = require("pulse.panel_view")

local M = {}

function M.changed_files()
	local root = git.root()
	local out, ok = git.system(git.status_args)
	local files = {}
	if ok and root then
		for _, e in ipairs(util.parse_status_z(out)) do
			if not e.raw_code:find("D") then
				files[#files + 1] = { path = e.path, abs = root .. "/" .. e.path }
			end
		end
	end
	return files
end

function M.index_entry(f)
	local entries = git.lines({ "git", "ls-files", "-s", "--", f.path })
	if not entries then
		return nil
	end
	if #entries == 0 then
		return { mode = vim.fn.executable(f.abs) == 1 and "100755" or "100644", sha = "" }
	end
	local mode, sha, stage = entries[1]:match("^(%d+) (%x+) (%d)\t")
	if #entries ~= 1 or stage ~= "0" or (mode ~= "100644" and mode ~= "100755") then
		return nil
	end
	return { mode = mode, sha = sha }
end

function M.index_lines(entry)
	if entry.sha == "" then
		return {}, true, true
	end
	local size, found = git.system({ "git", "cat-file", "-s", entry.sha })
	local limit = found and view.classify(tonumber(vim.trim(size)))
	if limit then
		return limit, false
	end
	local raw, ok = git.system({ "git", "cat-file", "blob", entry.sha })
	if not ok then
		return { raw }, false
	end
	local placeholder = view.classify(#raw, raw)
	if placeholder then
		return placeholder, false
	end
	local eol = raw:sub(-1) == "\n"
	local lines = raw == "" and {} or vim.split(raw, "\n", { plain = true })
	if eol then
		lines[#lines] = nil
	end
	return lines, true, eol
end

-- Replaces the staged content of `path` without touching the working file.
function M.write_index(path, mode, lines, eol)
	local text = table.concat(lines, "\n") .. (#lines > 0 and eol and "\n" or "")
	local sha, ok = git.system({ "git", "hash-object", "-w", "--stdin" }, text)
	if not ok then
		return false, sha
	end
	local err
	err, ok = git.system({ "git", "update-index", "--add", "--cacheinfo", mode .. "," .. vim.trim(sha) .. "," .. path })
	return ok, err
end

function M.add(path)
	local err, ok = git.system({ "git", "add", "--", path })
	return ok, err
end

return M
