-- Friction-free writing flows: quick capture, daily note, project index.
local M = {}

local project = require("notes.project")
local store = require("notes.store")
local util = require("notes.util")
local config = require("notes.config")

--- Open `path` and place the cursor at the end, optionally entering insert mode.
---@param path string
---@param insert boolean|nil
local function open_at_end(path, insert)
  require("notes").open(path)
  local last = vim.api.nvim_buf_line_count(0)
  pcall(vim.api.nvim_win_set_cursor, 0, { last, 0 })
  vim.cmd("normal! G$")
  if insert then
    vim.cmd("startinsert!")
  end
end

--- Prompt for a title and create+open a new note in the project's notes dir.
function M.capture()
  local dir = project.ensure_dir()
  vim.ui.input({ prompt = "Note title: " }, function(title)
    if not title or vim.trim(title) == "" then
      return
    end
    local path, err = store.create_note(dir, title)
    if not path then
      return util.error(err)
    end
    open_at_end(path, true)
    if require("notes.tree").is_open() then
      require("notes.tree").refresh()
    end
  end)
end

--- Open (creating if needed) today's daily note under <dir>/<daily.subdir>/.
function M.daily()
  local dir = project.ensure_dir()
  local sub = util.join(dir, config.options.daily.subdir)
  util.mkdirp(sub)
  local date = os.date(config.options.daily.format)
  local path = util.join(sub, date .. ".md")
  if not util.exists(path) then
    local fd = io.open(path, "w")
    if not fd then
      return util.error("Could not create daily note " .. path)
    end
    fd:write("# " .. date .. "\n\n")
    fd:close()
  end
  open_at_end(path, true)
  if require("notes.tree").is_open() then
    require("notes.tree").refresh()
  end
end

--- Open (creating if needed) the project's index/landing note.
function M.index()
  local dir = project.ensure_dir()
  local path = util.join(dir, "index.md")
  if not util.exists(path) then
    local fd = io.open(path, "w")
    if not fd then
      return util.error("Could not create index " .. path)
    end
    fd:write("# " .. project.label() .. "\n\n")
    fd:close()
  end
  require("notes").open(path)
end

return M
