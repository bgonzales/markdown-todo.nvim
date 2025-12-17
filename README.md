# markdown-todo.nvim

A Neovim plugin for managing markdown todo lists with smart parent/child state synchronization.

## Features

- **Toggle todos** with a single keypress
- **Cascade state changes** - checking a parent automatically checks all children
- **Auto-complete parents** - when all children are checked, parent gets checked too
- **Smart `o` key** - creates new todo items when on a todo line, normal behavior otherwise
- **Nested todos** - create child todos with proper indentation

## Installation

### [lazy.nvim](https://github.com/folke/lazy.nvim)

```lua
{
  "bgonzales/markdown-todo.nvim",
  ft = "markdown",
  opts = {},
}
```

### [packer.nvim](https://github.com/wbthomason/packer.nvim)

```lua
use {
  "bgonzales/markdown-todo.nvim",
  ft = "markdown",
  config = function()
    require("markdown-todo").setup()
  end,
}
```

## Configuration

```lua
require("markdown-todo").setup({
  keymaps = {
    toggle = "<CR>",           -- Toggle todo under cursor
    toggle_alt = "<leader>tt", -- Alternative toggle keymap
    new_todo = "<leader>tn",   -- Create new todo at same level
    new_nested = "<leader>tN", -- Create nested (child) todo
    smart_open = "o",          -- Smart 'o' that continues todo lists
  },
  signs = {
    unchecked = " ",
    checked = "x",
  },
  auto_update_parent = true,   -- Auto-check parent when all children complete
  auto_update_children = true, -- Cascade state changes to children
})
```

### Disable specific keymaps

Set any keymap to `false` to disable it:

```lua
require("markdown-todo").setup({
  keymaps = {
    smart_open = false, -- Don't override 'o' key
  },
})
```

## Usage

### Keymaps (default)

| Key | Description |
|-----|-------------|
| `<CR>` | Toggle todo under cursor |
| `<leader>tt` | Toggle todo (alternative) |
| `<leader>tn` | Create new todo at same level |
| `<leader>tN` | Create new nested todo |
| `o` | Smart open - continues todo list or normal `o` |

### Commands

- `:MarkdownTodoToggle` - Toggle the todo under cursor
- `:MarkdownTodoNew` - Create a new todo
- `:MarkdownTodoNew!` - Create a new nested todo

### Example

```markdown
- [ ] Project tasks
  - [ ] Design phase
    - [ ] Create wireframes
    - [ ] Review with team
  - [ ] Implementation
    - [ ] Set up repository
    - [ ] Write initial code
```

When you check all items under "Design phase", it automatically gets checked.
When you uncheck "Project tasks", all nested items get unchecked.

https://github.com/user-attachments/assets/3622eb86-e5f4-440a-8a66-c90991290882

## License

MIT
