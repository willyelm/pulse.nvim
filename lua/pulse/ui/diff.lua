local M = {}
-- The diff palette shared by the preview and the git review tab: a Pulse* group when the theme gives it
-- colors, else the standard Diff* group. Resolved per call, so a colorscheme loaded after Pulse applies.
-- (A declared-but-empty group would paint nothing, so it doesn't count.)
local function pick(name, fallback)
  return next(vim.api.nvim_get_hl(0, { name = name, link = false })) and name or fallback
end
function M.groups()
  local add, delete = pick("PulseDiffAdd", "DiffAdd"), pick("PulseDiffDelete", "DiffDelete")
  return { add = add, delete = delete, num_add = pick("PulseDiffNAdd", add), num_delete = pick("PulseDiffNDelete", delete) }
end
local PRIO_CONTENT = 20
local PRIO_NUM = 200
local PRIO_SIGN = 210
local CONTENT_PAD = 160
local function norm(lines)
  local out = {}
  for i, v in ipairs(type(lines) == "table" and lines or {}) do
    out[i] = tostring(v or "")
  end
  return out
end
local function rows_from_hunks(old_l, new_l, hunks, old_start, new_start)
  local rows, oi, ni = {}, 1, 1
  local function push(old_ln, new_ln, sign, text, hunk)
    rows[#rows + 1] = { old = old_ln, new = new_ln, sign = sign, text = text, hunk = hunk }
  end
  local function flush_equal(to_oi, to_ni)
    while oi < to_oi and ni < to_ni do
      push(old_start + oi - 1, new_start + ni - 1, " ", new_l[ni] or "")
      oi, ni = oi + 1, ni + 1
    end
  end
  for _, h in ipairs(hunks) do
    local sa, ca, sb, cb = h[1], h[2], h[3], h[4]
    -- A side with no lines is reported as the line *before* the change; make it the first line after, so the
    -- unchanged rows in front of a pure insertion or deletion are kept and numbered correctly.
    if ca == 0 then sa = sa + 1 end
    if cb == 0 then sb = sb + 1 end
    flush_equal(sa, sb)
    for i = sa, sa + ca - 1 do push(old_start + i - 1, nil, "-", old_l[i] or "", h) end
    for i = sb, sb + cb - 1 do push(nil, new_start + i - 1, "+", new_l[i] or "", h) end
    oi, ni = sa + ca, sb + cb
  end
  flush_equal(#old_l + 1, #new_l + 1)
  return rows
end
local function trim(rows, context)
  context = (context == nil) and 3 or context
  if context < 0 then return rows end
  local keep, changed = {}, false
  for i, r in ipairs(rows) do
    if r.sign ~= " " then
      changed = true
      for j = math.max(1, i - context), math.min(#rows, i + context) do keep[j] = true end
    end
  end
  if not changed then return rows end
  local out = {}
  for i, r in ipairs(rows) do if keep[i] then out[#out + 1] = r end end
  return out
end
local function add_hl(highlights, group, row, start_col, end_col, priority, hl_mode)
  if not group then return end
  local item = { group = group, row = row, start_col = start_col, end_col = end_col, priority = priority }
  if hl_mode then
    item.hl_mode = hl_mode
  end
  highlights[#highlights + 1] = item
end

function M.rows(old_lines, new_lines, opts)
  opts = opts or {}
  local old_l = norm(vim.deepcopy(old_lines))
  local new_l = norm(vim.deepcopy(new_lines))
  -- Every line ends in a newline, the last one included: xdiff sees "b" and "b\n" as different lines, so an
  -- unterminated last line would show up as removed-and-re-added whenever lines are appended after it.
  local function joined(lines)
    return #lines > 0 and (table.concat(lines, "\n") .. "\n") or ""
  end
  local ok, hunks = pcall(vim.diff, joined(old_l), joined(new_l), {
    result_type = "indices",
    algorithm = opts.algorithm or "myers",
    indent_heuristic = opts.indent_heuristic,
  })
  return trim(rows_from_hunks(old_l, new_l, (ok and type(hunks) == "table") and hunks or {}, opts.old_start or 1, opts.new_start or 1), opts.context)
end

function M.from_lines(old_lines, new_lines, opts)
  local rows = M.rows(old_lines, new_lines, opts)
  if #rows == 0 then
    return { "No changes" }, {}, 1
  end
  local mo, mn = 1, 1
  for _, r in ipairs(rows) do
    if r.old and r.old > mo then mo = r.old end
    if r.new and r.new > mn then mn = r.new end
  end
  local w_old, w_new = math.max(#tostring(mo), 2), math.max(#tostring(mn), 2)
  local lines, highlights, focus = {}, {}, nil
  local g = M.groups()
  local styles = {
    ["+"] = { content = g.add, num = g.num_add, sign = g.add },
    ["-"] = { content = g.delete, num = g.num_delete, sign = g.delete },
  }

  for i, r in ipairs(rows) do
    local line = string.format(" %" .. w_old .. "s %" .. w_new .. "s  %s %s", r.old or "", r.new or "", r.sign, r.text or "")
    local row = i - 1
    local num_end_col = w_old + w_new + 3
    local style = styles[r.sign]

    add_hl(highlights, "LineNr", row, 0, num_end_col, PRIO_NUM - 1, "replace")
    if style then
      focus = focus or i
      line = line .. string.rep(" ", CONTENT_PAD)
      add_hl(highlights, style.num, row, 0, num_end_col, PRIO_NUM, "replace")
      add_hl(highlights, style.sign, row, num_end_col, num_end_col + 3, PRIO_SIGN, "replace")
      add_hl(highlights, style.content, row, num_end_col + 3, #line, PRIO_CONTENT, "combine")
    end
    lines[i] = line
  end
  return lines, highlights, focus or 1
end
return M
