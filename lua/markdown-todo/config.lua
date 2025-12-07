---@class MarkdownTodoConfig
---@field keymaps MarkdownTodoKeymaps
---@field signs MarkdownTodoSigns
---@field auto_update_parent boolean
---@field auto_update_children boolean

---@class MarkdownTodoKeymaps
---@field toggle string|false
---@field toggle_alt string|false
---@field new_todo string|false
---@field new_nested string|false
---@field smart_open string|false

---@class MarkdownTodoSigns
---@field unchecked string
---@field checked string

local M = {}

---@type MarkdownTodoConfig
M.defaults = {
  keymaps = {
    toggle = "<CR>",
    toggle_alt = "<leader>tt",
    new_todo = "<leader>tn",
    new_nested = "<leader>tN",
    smart_open = "o",
  },
  signs = {
    unchecked = " ",
    checked = "x",
  },
  auto_update_parent = true,
  auto_update_children = true,
}

---@type MarkdownTodoConfig
M.options = {}

---@param opts? MarkdownTodoConfig
function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", {}, M.defaults, opts or {})
end

return M
