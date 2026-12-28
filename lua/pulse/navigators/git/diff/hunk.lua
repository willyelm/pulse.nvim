-- Line arithmetic on hunks ({ old_start, old_count, new_start, new_count }). No editor state.
local M = {}

-- Highlight the changed part of paired replacement lines, keeping the
-- surrounding syntax and indentation easy to scan. Columns are UTF-8 bytes.
function M.changed_columns(a, b)
	local prefix, suffix = 0, 0
	while prefix < math.min(#a, #b) and a:byte(prefix + 1) == b:byte(prefix + 1) do
		prefix = prefix + 1
	end
	while suffix < math.min(#a, #b) - prefix and a:byte(#a - suffix) == b:byte(#b - suffix) do
		suffix = suffix + 1
	end
	local function continuation(byte)
		return byte and byte >= 128 and byte < 192
	end
	while prefix > 0 and (continuation(a:byte(prefix + 1)) or continuation(b:byte(prefix + 1))) do
		prefix = prefix - 1
	end
	while suffix > 0 and (continuation(a:byte(#a - suffix + 1)) or continuation(b:byte(#b - suffix + 1))) do
		suffix = suffix - 1
	end
	local stop = #a - suffix
	-- Nil when nothing or the whole line differs: the line highlight already says that.
	if prefix < stop and (prefix > 0 or stop < #a) then
		return prefix, stop
	end
end

local function span(start, count)
	return count == 0 and start or start - 1, count
end

local function slice(lines, start, count)
	local result = {}
	for i = start + 1, start + count do
		result[#result + 1] = lines[i]
	end
	return result
end

-- The edit that restores the working lines: the whole hunk, or only the line at `row`.
function M.restore(old, row, line_only)
	local h = row.hunk
	local old_start, old_count = span(h[1], h[2])
	local new_start, new_count = span(h[3], h[4])
	local replacement = slice(old, old_start, old_count)
	if line_only then
		-- Pair replacement lines by their position within the hunk. Unpaired rows
		-- are pure additions or deletions.
		local offset = row.sign == "+" and row.new - new_start - 1 or row.old - old_start - 1
		new_start = new_start + math.min(offset, new_count)
		new_count = offset < new_count and 1 or 0
		replacement = offset < old_count and { old[old_start + offset + 1] } or {}
	end
	return new_start, new_count, replacement
end

-- `old` with hunk `h` taken from `new`, and whether the hunk ends both files.
function M.stage(old, new, h)
	local a, ac = span(h[1], h[2])
	local b, bc = span(h[3], h[4])
	local lines = slice(old, 0, a)
	vim.list_extend(lines, slice(new, b, bc))
	vim.list_extend(lines, slice(old, a + ac, #old - a - ac))
	return lines, a + ac == #old and b + bc == #new
end

return M
