-- Configuration: defaults merged with user opts, plus keymap wiring.
local M = {}

---@class notes.DailyConfig
---@field subdir string
---@field format string

---@class notes.Config
---@field prefix string|false  keymap group prefix; false to wire your own
---@field panel "float"|"split"
---@field width integer
---@field location "auto"|"central"|"repo"
---@field central_dir string
---@field repo_markers string[]
---@field daily notes.DailyConfig
---@field links table
---@field icons table<string,string>

---@type notes.Config
local defaults = {
  prefix = "<leader>zn",
  panel = "float",
  width = 36,
  location = "auto",
  central_dir = vim.fn.stdpath("data") .. "/notes",
  repo_markers = {
    ".notes",
    "notes",
    ".notesrc",
    ".nvim-notes",
    ".nvim.lua",
    ".lazy.lua",
    ".nvimrc",
  },
  daily = {
    subdir = "journal",
    format = "%Y-%m-%d",
  },
  links = {
    -- How [[ completion is provided:
    --   "picker" - buffer-local insert-mode [[ mapping that opens a picker
    --   "blink"  - rely on the blink.cmp source (register "notes.blink"); no [[ map
    --   "none"   - no completion trigger
    completion = "picker",
    insert_key = "[[", -- insert-mode trigger when completion == "picker" (false to disable)
    follow_key = "gf", -- normal-mode follow-link mapping (false to disable)
  },
  icons = {
    dir = "󰉋",
    dir_open = "󰝰",
    note = "󰈙",
    daily = "󰃭",
  },
}

---@type notes.Config
M.options = vim.deepcopy(defaults)

--- The keymap group: { suffix, function-name-in-init, description }
M.keymaps = {
  { "n", "toggle", "Toggle notes tree" },
  { "f", "find", "Find note (project)" },
  { "F", "find_all", "Find note (all projects)" },
  { "g", "grep", "Grep notes" },
  { "c", "capture", "Capture / new note" },
  { "d", "daily", "Daily note" },
  { "i", "index", "Project index note" },
  { "o", "open_last", "Open last note" },
  { "p", "switch_project", "Switch project notes" },
  { "b", "backlinks", "Backlinks to current note" },
  { "x", "broken_links", "Find broken links" },
}

---@param opts notes.Config|nil
function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
  return M.options
end

--- Wire the `<prefix>` keymap group to the public API in init.lua.
function M.apply_keymaps()
  local prefix = M.options.prefix
  if not prefix then
    return
  end
  local notes = require("notes")

  -- Register the which-key group label when which-key is present.
  local ok, wk = pcall(require, "which-key")
  if ok then
    wk.add({ { prefix, group = "notes" } })
  end

  for _, map in ipairs(M.keymaps) do
    local suffix, fn, desc = map[1], map[2], map[3]
    vim.keymap.set("n", prefix .. suffix, function()
      notes[fn]()
    end, { desc = desc, silent = true })
  end
end

return M
