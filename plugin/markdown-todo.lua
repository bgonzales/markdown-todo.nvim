if vim.g.loaded_markdown_todo then
  return
end
vim.g.loaded_markdown_todo = true

vim.api.nvim_create_user_command("MarkdownTodoToggle", function()
  require("markdown-todo").toggle()
end, { desc = "Toggle markdown todo under cursor" })

vim.api.nvim_create_user_command("MarkdownTodoNew", function(opts)
  require("markdown-todo").new_todo(opts.bang)
end, { desc = "Create new todo (use ! for nested)", bang = true })
