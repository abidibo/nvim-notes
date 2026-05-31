-- Public API + setup entrypoint for nvim-notes.
local M = {}

local config = require("notes.config")

M.config = config.options

--- Open `path` in the most recent normal (non-notes) window, tracking it as the
--- last opened note. Creates parent dirs handled by the caller/store.
---@param path string
function M.open(path)
  local tree = require("notes.tree")
  -- Prefer a real editor window over the tree panel.
  local win = tree.editor_win()
  if win and vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_set_current_win(win)
  end
  vim.cmd("edit " .. vim.fn.fnameescape(path))
  M._last = path
end

----------------------------------------------------------------------
-- Keymap / command targets (names referenced by config.keymaps)
----------------------------------------------------------------------

function M.toggle()
  require("notes.tree").toggle()
end

function M.find()
  require("notes.picker").find("project")
end

function M.find_all()
  require("notes.picker").find("all")
end

function M.grep()
  require("notes.picker").grep()
end

function M.switch_project()
  require("notes.picker").switch_project()
end

function M.capture()
  require("notes.capture").capture()
end

function M.daily()
  require("notes.capture").daily()
end

function M.index()
  require("notes.capture").index()
end

function M.open_last()
  if M._last and require("notes.util").exists(M._last) then
    M.open(M._last)
  else
    require("notes.util").warn("No note opened yet this session")
  end
end

function M.backlinks()
  require("notes.links").backlinks()
end

function M.broken_links()
  require("notes.links").broken_links()
end

----------------------------------------------------------------------

---@param opts notes.Config|nil
function M.setup(opts)
  M.config = config.setup(opts)
  config.apply_keymaps()
  require("notes.links").setup()
end

return M
