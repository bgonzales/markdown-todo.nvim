.PHONY: test test-file lint

PLENARY_DIR ?= /tmp/plenary.nvim

# Clone plenary if not present
$(PLENARY_DIR):
	git clone https://github.com/nvim-lua/plenary.nvim $(PLENARY_DIR)

# Run all tests
test: $(PLENARY_DIR)
	nvim --headless -u tests/test_init.lua -c "PlenaryBustedDirectory tests/ {minimal_init = 'tests/test_init.lua'}"

# Run a specific test file (usage: make test-file FILE=tests/markdown_todo_spec.lua)
test-file: $(PLENARY_DIR)
	nvim --headless -u tests/test_init.lua -c "PlenaryBustedFile $(FILE)"

# Format code with stylua
lint:
	stylua --check lua/ tests/

format:
	stylua lua/ tests/
