local todo = require("markdown-todo")

-- Helper to set buffer content and filetype
local function setup_buffer(lines)
  vim.cmd("enew!")
  vim.bo.filetype = "markdown"
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
end

-- Helper to get buffer content
local function get_lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

-- Helper to set cursor position (1-indexed line, 0-indexed col)
local function set_cursor(line, col)
  vim.api.nvim_win_set_cursor(0, { line, col or 0 })
end

describe("markdown-todo", function()
  before_each(function()
    todo.setup({})
  end)

  describe("toggle", function()
    it("should toggle todo state", function()
      setup_buffer({ "- [ ] Task" })
      set_cursor(1)

      todo.toggle()
      assert.are.same({ "- [x] Task" }, get_lines())

      todo.toggle()
      assert.are.same({ "- [ ] Task" }, get_lines())
    end)

    it("should not modify non-todo lines", function()
      setup_buffer({ "Regular text" })
      set_cursor(1)

      todo.toggle()

      assert.are.same({ "Regular text" }, get_lines())
    end)
  end)

  describe("parent-child cascade", function()
    it("should cascade state to all descendants when toggling parent", function()
      setup_buffer({
        "- [ ] Parent",
        "  - [ ] Child 1",
        "    - [ ] Grandchild",
        "  - [ ] Child 2",
      })
      set_cursor(1)

      todo.toggle()

      assert.are.same({
        "- [x] Parent",
        "  - [x] Child 1",
        "    - [x] Grandchild",
        "  - [x] Child 2",
      }, get_lines())
    end)

    it("should sync parent when all children are checked", function()
      setup_buffer({
        "- [ ] Parent",
        "  - [x] Child 1",
        "  - [ ] Child 2",
      })
      set_cursor(3)

      todo.toggle()

      assert.are.same({
        "- [x] Parent",
        "  - [x] Child 1",
        "  - [x] Child 2",
      }, get_lines())
    end)

    it("should uncheck parent when a child is unchecked", function()
      setup_buffer({
        "- [x] Parent",
        "  - [x] Child 1",
        "  - [x] Child 2",
      })
      set_cursor(2)

      todo.toggle()

      assert.are.same({
        "- [ ] Parent",
        "  - [ ] Child 1",
        "  - [x] Child 2",
      }, get_lines())
    end)

    it("should only affect descendants, not siblings", function()
      setup_buffer({
        "- [ ] Parent 1",
        "  - [ ] Child of P1",
        "- [ ] Parent 2",
      })
      set_cursor(1)

      todo.toggle()

      assert.are.same({
        "- [x] Parent 1",
        "  - [x] Child of P1",
        "- [ ] Parent 2",
      }, get_lines())
    end)
  end)

  describe("mixed content", function()
    it("should handle non-todo lines and empty lines between todos", function()
      setup_buffer({
        "- [ ] Parent",
        "  Description text",
        "",
        "  - [ ] Child",
      })
      set_cursor(1)

      todo.toggle()

      assert.are.same({
        "- [x] Parent",
        "  Description text",
        "",
        "  - [x] Child",
      }, get_lines())
    end)

    it("should stop at non-indented content", function()
      setup_buffer({
        "- [ ] Parent",
        "  - [ ] Child",
        "Not indented",
        "  - [ ] Not a child",
      })
      set_cursor(1)

      todo.toggle()

      assert.are.same({
        "- [x] Parent",
        "  - [x] Child",
        "Not indented",
        "  - [ ] Not a child",
      }, get_lines())
    end)
  end)

  describe("new_todo", function()
    local original_cmd
    before_each(function()
      original_cmd = vim.cmd
      vim.cmd = function(cmd)
        if cmd ~= "startinsert!" then
          original_cmd(cmd)
        end
      end
    end)
    after_each(function()
      vim.cmd = original_cmd
    end)

    it("should create sibling or nested todo", function()
      setup_buffer({ "- [ ] Task" })
      set_cursor(1)
      vim.bo.expandtab = true
      vim.bo.shiftwidth = 2

      todo.new_todo(false)
      assert.are.same({ "- [ ] Task", "- [ ] " }, get_lines())

      setup_buffer({ "- [ ] Parent" })
      set_cursor(1)
      vim.bo.expandtab = true
      vim.bo.shiftwidth = 2
      todo.new_todo(true)
      assert.are.same({ "- [ ] Parent", "  - [ ] " }, get_lines())
    end)

    it("should uncheck parent chain when creating new child", function()
      setup_buffer({
        "- [x] Grandparent",
        "  - [x] Parent",
        "    - [x] Child",
      })
      set_cursor(3)
      vim.bo.expandtab = true
      vim.bo.shiftwidth = 2

      todo.new_todo(false)

      assert.are.same({
        "- [ ] Grandparent",
        "  - [ ] Parent",
        "    - [x] Child",
        "    - [ ] ",
      }, get_lines())
    end)
  end)

  describe("custom signs", function()
    it("should work with custom signs including special regex chars", function()
      todo.setup({ signs = { unchecked = ".", checked = "*" } })
      setup_buffer({
        "- [.] Parent",
        "  - [.] Child",
      })
      set_cursor(1)

      todo.toggle()

      assert.are.same({
        "- [*] Parent",
        "  - [*] Child",
      }, get_lines())
    end)
  end)

  describe("config options", function()
    it("should respect auto_update_children = false", function()
      todo.setup({ auto_update_children = false })
      setup_buffer({
        "- [ ] Parent",
        "  - [ ] Child",
      })
      set_cursor(1)

      todo.toggle()

      assert.are.same({
        "- [x] Parent",
        "  - [ ] Child",
      }, get_lines())
    end)

    it("should respect auto_update_parent = false", function()
      todo.setup({ auto_update_parent = false })
      setup_buffer({
        "- [ ] Parent",
        "  - [ ] Child",
      })
      set_cursor(2)

      todo.toggle()

      assert.are.same({
        "- [ ] Parent",
        "  - [x] Child",
      }, get_lines())
    end)
  end)
end)
