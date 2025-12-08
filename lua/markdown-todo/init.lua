---@class MarkdownTodo
---@field config MarkdownTodoConfig
---@field setup fun(opts?: MarkdownTodoConfig)
---@field toggle fun()
---@field new_todo fun(nested?: boolean)
---@field smart_open_below fun()

local M = {}

local config = require("markdown-todo.config")

-- Cached pattern to avoid rebuilding on every parse
local cached_pattern = nil
local cached_signs = nil

--- Escape special Lua pattern characters
---@param str string
---@return string
local function escape_pattern(str)
  return str:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
end

--- Escape special characters for use inside a Lua character class [...]
--- In character classes: ^ at start, - in middle, ] anywhere, and % need escaping
---@param str string
---@return string
local function escape_char_class(str)
  -- Escape %, ], ^, and -
  return str:gsub("([%%%]%^%-])", "%%%1")
end

--- Build the todo pattern dynamically based on configured signs (with caching)
---@return string
local function get_todo_pattern()
  local signs = config.options.signs
  -- Rebuild pattern only if signs changed
  if cached_pattern and cached_signs and
     cached_signs.unchecked == signs.unchecked and
     cached_signs.checked == signs.checked then
    return cached_pattern
  end

  local unchecked = escape_char_class(signs.unchecked)
  local checked = escape_char_class(signs.checked)
  cached_pattern = "^(%s*)%- %[([" .. unchecked .. checked .. "])%]"
  cached_signs = { unchecked = signs.unchecked, checked = signs.checked }
  return cached_pattern
end

---@param line string
---@return boolean is_todo
---@return string|nil indent
---@return string|nil state
local function parse_todo(line)
  local pattern = get_todo_pattern()
  local indent, state = line:match(pattern)
  if indent then
    return true, indent, state
  end
  return false, nil, nil
end

---@param indent string
---@return number
local function get_indent_level(indent)
  local normalized = indent:gsub("\t", "    ")
  return #normalized
end

---@param lnum number
---@param new_state string
local function set_todo_state(lnum, new_state)
  local line = vim.api.nvim_buf_get_lines(0, lnum - 1, lnum, false)[1]
  local is_todo, _, current_state = parse_todo(line)

  if not is_todo or current_state == new_state then
    return
  end

  local old_pattern = "%- %[" .. escape_pattern(current_state) .. "%]"
  local new_line = line:gsub(old_pattern, "- [" .. new_state .. "]", 1)
  vim.api.nvim_buf_set_lines(0, lnum - 1, lnum, false, { new_line })
end

---@param lnum number
---@return boolean changed
---@return string|nil new_state
local function toggle_todo_at_line(lnum)
  local line = vim.api.nvim_buf_get_lines(0, lnum - 1, lnum, false)[1]
  local is_todo, _, current_state = parse_todo(line)

  if not is_todo then
    return false, nil
  end

  local signs = config.options.signs
  local new_state = current_state == signs.unchecked and signs.checked or signs.unchecked
  local old_pattern = "%- %[" .. escape_pattern(current_state) .. "%]"
  local new_line = line:gsub(old_pattern, "- [" .. new_state .. "]", 1)
  vim.api.nvim_buf_set_lines(0, lnum - 1, lnum, false, { new_line })

  return true, new_state
end

-- Batch size for reading lines (balance between IPC calls and memory)
local BATCH_SIZE = 100

---@param parent_lnum number
---@param parent_indent_level number
---@return table[] descendants
local function find_all_descendants(parent_lnum, parent_indent_level)
  local descendants = {}
  local total_lines = vim.api.nvim_buf_line_count(0)
  local start_lnum = parent_lnum + 1

  while start_lnum <= total_lines do
    local end_lnum = math.min(start_lnum + BATCH_SIZE - 1, total_lines)
    local lines = vim.api.nvim_buf_get_lines(0, start_lnum - 1, end_lnum, false)

    for i, line in ipairs(lines) do
      local lnum = start_lnum + i - 1
      local is_todo, indent, state = parse_todo(line)

      if is_todo then
        local level = get_indent_level(indent)
        if level > parent_indent_level then
          table.insert(descendants, { lnum = lnum, state = state, indent = indent })
        else
          return descendants
        end
      elseif line:match("^%s*$") then
        -- continue past empty lines
      else
        local line_indent_level = get_indent_level(line:match("^(%s*)") or "")
        if line_indent_level <= parent_indent_level then
          return descendants
        end
      end
    end

    start_lnum = end_lnum + 1
  end

  return descendants
end

---@param parent_lnum number
---@param parent_indent_level number
---@return table[] children
local function find_direct_children(parent_lnum, parent_indent_level)
  local children = {}
  local total_lines = vim.api.nvim_buf_line_count(0)
  local first_child_indent_level = nil
  local start_lnum = parent_lnum + 1

  while start_lnum <= total_lines do
    local end_lnum = math.min(start_lnum + BATCH_SIZE - 1, total_lines)
    local lines = vim.api.nvim_buf_get_lines(0, start_lnum - 1, end_lnum, false)

    for i, line in ipairs(lines) do
      local lnum = start_lnum + i - 1
      local is_todo, indent, state = parse_todo(line)

      if is_todo then
        local level = get_indent_level(indent)
        if level > parent_indent_level then
          if first_child_indent_level == nil then
            first_child_indent_level = level
          end
          if level == first_child_indent_level then
            table.insert(children, { lnum = lnum, state = state, indent = indent })
          end
        else
          return children
        end
      elseif line:match("^%s*$") then
        -- continue past empty lines
      else
        local line_indent_level = get_indent_level(line:match("^(%s*)") or "")
        if line_indent_level <= parent_indent_level then
          return children
        end
      end
    end

    start_lnum = end_lnum + 1
  end

  return children
end

---@param child_lnum number
---@param child_indent_level number
---@return number|nil parent_lnum
local function find_parent_todo(child_lnum, child_indent_level)
  local end_lnum = child_lnum - 1

  while end_lnum >= 1 do
    local start_lnum = math.max(end_lnum - BATCH_SIZE + 1, 1)
    local lines = vim.api.nvim_buf_get_lines(0, start_lnum - 1, end_lnum, false)

    -- Process lines in reverse order (from end_lnum down to start_lnum)
    for i = #lines, 1, -1 do
      local lnum = start_lnum + i - 1
      local line = lines[i]
      local is_todo, indent, _ = parse_todo(line)

      if is_todo then
        local level = get_indent_level(indent)
        if level < child_indent_level then
          return lnum
        end
      end
    end

    end_lnum = start_lnum - 1
  end

  return nil
end

---@param parent_lnum number
---@param new_state string
local function cascade_state_to_children(parent_lnum, new_state)
  if not config.options.auto_update_children then
    return
  end

  local line = vim.api.nvim_buf_get_lines(0, parent_lnum - 1, parent_lnum, false)[1]
  local _, indent, _ = parse_todo(line)
  local parent_indent_level = get_indent_level(indent)

  local descendants = find_all_descendants(parent_lnum, parent_indent_level)

  for _, descendant in ipairs(descendants) do
    set_todo_state(descendant.lnum, new_state)
  end
end

---@param lnum number
local function sync_parent_state(lnum)
  if not config.options.auto_update_parent then
    return
  end

  local line = vim.api.nvim_buf_get_lines(0, lnum - 1, lnum, false)[1]
  local is_todo, indent, _ = parse_todo(line)

  if not is_todo then
    return
  end

  local current_indent_level = get_indent_level(indent)
  local parent_lnum = find_parent_todo(lnum, current_indent_level)

  if not parent_lnum then
    return
  end

  local parent_line = vim.api.nvim_buf_get_lines(0, parent_lnum - 1, parent_lnum, false)[1]
  local _, parent_indent_str, parent_state = parse_todo(parent_line)
  local parent_indent_level = get_indent_level(parent_indent_str)

  local siblings = find_direct_children(parent_lnum, parent_indent_level)

  local signs = config.options.signs
  local all_siblings_complete = true
  -- Use the state already captured by find_direct_children (no extra reads needed)
  for _, sibling in ipairs(siblings) do
    if sibling.state ~= signs.checked then
      all_siblings_complete = false
      break
    end
  end

  if all_siblings_complete and parent_state == signs.unchecked then
    local old_pattern = "%- %[" .. escape_pattern(signs.unchecked) .. "%]"
    local new_parent = parent_line:gsub(old_pattern, "- [" .. signs.checked .. "]", 1)
    vim.api.nvim_buf_set_lines(0, parent_lnum - 1, parent_lnum, false, { new_parent })
    sync_parent_state(parent_lnum)
  elseif not all_siblings_complete and parent_state == signs.checked then
    local old_pattern = "%- %[" .. escape_pattern(signs.checked) .. "%]"
    local new_parent = parent_line:gsub(old_pattern, "- [" .. signs.unchecked .. "]", 1)
    vim.api.nvim_buf_set_lines(0, parent_lnum - 1, parent_lnum, false, { new_parent })
    sync_parent_state(parent_lnum)
  end
end

function M.toggle()
  local lnum = vim.api.nvim_win_get_cursor(0)[1]

  local changed, new_state = toggle_todo_at_line(lnum)
  if changed then
    cascade_state_to_children(lnum, new_state)
    sync_parent_state(lnum)
  end
end

---@param nested? boolean
function M.new_todo(nested)
  local lnum = vim.api.nvim_win_get_cursor(0)[1]
  local line = vim.api.nvim_buf_get_lines(0, lnum - 1, lnum, false)[1]
  local is_todo, indent, _ = parse_todo(line)

  local new_indent = ""
  if is_todo then
    new_indent = indent
    if nested then
      local use_tabs = not vim.bo.expandtab
      if use_tabs then
        new_indent = new_indent .. "\t"
      else
        local shiftwidth = vim.bo.shiftwidth
        if shiftwidth == 0 then
          shiftwidth = vim.bo.tabstop
        end
        new_indent = new_indent .. string.rep(" ", shiftwidth)
      end
    end
  else
    new_indent = line:match("^(%s*)") or ""
  end

  local signs = config.options.signs
  local new_line = new_indent .. "- [" .. signs.unchecked .. "] "
  vim.api.nvim_buf_set_lines(0, lnum, lnum, false, { new_line })

  -- Sync parent state since we added a new unchecked child
  local new_lnum = lnum + 1
  sync_parent_state(new_lnum)

  vim.api.nvim_win_set_cursor(0, { new_lnum, #new_line })
  vim.cmd("startinsert!")
end

function M.smart_open_below()
  local lnum = vim.api.nvim_win_get_cursor(0)[1]
  local line = vim.api.nvim_buf_get_lines(0, lnum - 1, lnum, false)[1]
  local is_todo, _, _ = parse_todo(line)

  if is_todo then
    local todo_text = line:match("%- %[.%]%s*(.*)")
    if todo_text == "" then
      vim.api.nvim_buf_set_lines(0, lnum - 1, lnum, false, { "" })
      vim.cmd("normal! o")
      vim.cmd("startinsert")
    else
      M.new_todo(false)
    end
  else
    vim.cmd("normal! o")
    vim.cmd("startinsert")
  end
end

local function setup_buffer_keymaps()
  local keymaps = config.options.keymaps

  if keymaps.toggle then
    vim.keymap.set("n", keymaps.toggle, M.toggle, { buffer = true, desc = "Toggle markdown todo" })
  end

  if keymaps.toggle_alt then
    vim.keymap.set("n", keymaps.toggle_alt, M.toggle, { buffer = true, desc = "[T]oggle [T]odo" })
  end

  if keymaps.new_todo then
    vim.keymap.set("n", keymaps.new_todo, function()
      M.new_todo(false)
    end, { buffer = true, desc = "[T]odo [N]ew" })
  end

  if keymaps.new_nested then
    vim.keymap.set("n", keymaps.new_nested, function()
      M.new_todo(true)
    end, { buffer = true, desc = "[T]odo [N]ested" })
  end

  if keymaps.smart_open then
    vim.keymap.set("n", keymaps.smart_open, M.smart_open_below, { buffer = true, desc = "Smart open below" })
  end
end

---@param opts? MarkdownTodoConfig
function M.setup(opts)
  config.setup(opts)

  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("MarkdownTodo", { clear = true }),
    pattern = "markdown",
    callback = setup_buffer_keymaps,
  })

  if vim.bo.filetype == "markdown" then
    setup_buffer_keymaps()
  end
end

return M
