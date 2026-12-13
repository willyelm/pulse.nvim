local M = {}

local ok_devicons, devicons = pcall(require, "nvim-web-devicons")
local FILE_ICON_FALLBACK = ""
local MAX_LABEL_LEN = 24

local function normalize_path(path)
  if not path or path == "" then
    return nil
  end
  return vim.fn.fnamemodify(path, ":p")
end

local function file_icon(path)
  if not ok_devicons then
    return FILE_ICON_FALLBACK, nil
  end
  local icon, hl = devicons.get_icon(vim.fn.fnamemodify(path, ":t"), vim.fn.fnamemodify(path, ":e"), { default = true })
  return icon or FILE_ICON_FALLBACK, hl
end

function M.file(path, bufnr)
  path = normalize_path(path)
  if not path then
    return nil
  end
  local icon, hl = file_icon(path)
  return {
    kind = "file",
    path = path,
    bufnr = bufnr,
    label = vim.fn.fnamemodify(path, ":t"),
    icon = icon,
    icon_hl = hl,
  }
end

function M.folder(path)
  path = normalize_path(path)
  if not path then
    return nil
  end
  path = path:gsub("/$", "")
  return {
    kind = "folder",
    path = path,
    label = vim.fn.fnamemodify(path, ":t"),
    icon = "󰉋",
    icon_hl = "Directory",
  }
end

function M.branch(name)
  if not name or name == "" then
    return nil
  end
  return {
    kind = "branch",
    name = name,
    label = name,
    icon = "",
  }
end

-- Live grep's replace mode: the search is fixed (shown as the input's label) and the input takes the
-- replacement. On the way out (<BS> on an empty input) `exit_prompt` and `exit_panel` restore the search,
-- inside `parent`, the scope it was entered from.
function M.replace(opts)
  if not (opts and opts.query and opts.query ~= "") then
    return nil
  end
  return {
    kind = "replace",
    name = (opts.cwd or "") .. "\n" .. opts.query,
    query = opts.query,
    cwd = opts.cwd,
    parent = opts.parent,
    exit_prompt = opts.exit_prompt,
    exit_panel = opts.exit_panel,
    label = opts.query,
    icon = "󰛔",
    icon_hl = "PulseReplaceNew",
  }
end

-- `done`: on_choice already ran, so closing skips the cancel.
function M.select(items, opts, on_choice)
  opts = opts or {}
  local prompt = (opts.prompt or "Select"):gsub("[:%s]+$", "")
  return {
    kind = "select",
    name = prompt,
    label = prompt,
    icon = "󰒅",
    items = items,
    format_item = opts.format_item,
    on_choice = on_choice,
    done = false,
  }
end

function M.workspace(path)
  path = normalize_path(path)
  if not path then
    return nil
  end
  path = path:gsub("/$", "")
  return {
    kind = "workspace",
    path = path,
    label = vim.fn.fnamemodify(path, ":t"),
  }
end

function M.from_buffer(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not M.valid_bufnr(bufnr) then
    return nil
  end
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path == "" then
    return nil
  end
  return M.file(path, bufnr)
end

function M.key(scope)
  if not scope then
    return ""
  end
  return table.concat({
    tostring(scope.kind or ""),
    tostring(scope.path or scope.name or ""),
    tostring(scope.bufnr or ""),
  }, ":")
end

local function display_label(scope)
  local label = tostring(scope and scope.label or "")
  if label == "" or #label <= MAX_LABEL_LEN then
    return label
  end
  return label:sub(1, MAX_LABEL_LEN - 3) .. "..."
end

function M.prompt_text(scope, opts)
  local label = display_label(scope)
  if not scope or label == "" then
    return ""
  end
  if opts and opts.no_icon then
    return label
  end
  return " " .. tostring(scope.icon or "") .. " " .. label .. " "
end

function M.prompt_matches(scope, prompt_prefix_len, opts)
  local label = display_label(scope)
  if not scope or label == "" or (opts and opts.no_icon) then
    return nil
  end
  local start_col = prompt_prefix_len or 0
  local text = M.prompt_text(scope, opts)
  local matches = {
    { start_col, start_col + #text, "PulseNormal" },
  }
  if scope.icon_hl then
    matches[#matches + 1] = { start_col, start_col + #(scope.icon or ""), scope.icon_hl }
  end
  return matches
end

function M.valid_bufnr(bufnr)
  return type(bufnr) == "number" and bufnr > 0 and vim.api.nvim_buf_is_valid(bufnr)
end

function M.resolve_bufnr(ctx)
  local scoped = ctx and ctx.context or nil
  local bufnr = nil

  if scoped and scoped.kind == "file" then
    bufnr = scoped.bufnr
    if not M.valid_bufnr(bufnr) and scoped.path and scoped.path ~= "" then
      local existing = vim.fn.bufnr(scoped.path)
      if type(existing) == "number" and existing > 0 then
        bufnr = existing
      else
        bufnr = vim.fn.bufadd(scoped.path)
      end
    end
  end

  if not M.valid_bufnr(bufnr) then
    bufnr = ctx and ctx.bufnr or nil
  end
  if not M.valid_bufnr(bufnr) then
    bufnr = vim.api.nvim_get_current_buf()
  end

  return M.valid_bufnr(bufnr) and bufnr or nil
end

function M.input_context(ctx, bufnr)
  local scoped = ctx and ctx.context or nil
  if scoped and scoped.kind == "file" and scoped.path and bufnr then
    return M.file(scoped.path, bufnr)
  end
  if bufnr then
    return M.from_buffer(bufnr)
  end
  return nil
end

return M
