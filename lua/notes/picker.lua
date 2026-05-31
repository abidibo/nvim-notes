-- Fuzzy find + grep over notes, built on snacks.picker when available with
-- graceful fallbacks to vim.ui.select / quickfix.
local M = {}

local project = require("notes.project")
local store = require("notes.store")
local util = require("notes.util")

---@return table|nil
local function snacks_picker()
  local ok, snacks = pcall(require, "snacks")
  if ok and snacks.picker then
    return snacks.picker
  end
  return nil
end

--- Build picker items (path, rel, title) for the notes under `dir`.
---@param dir string
---@param prefix string|nil  prepended to rel (e.g. project name for cross-project)
---@return table[]
local function items_for(dir, prefix)
  local items = {}
  for _, node in ipairs(store.flatten_notes(store.scan(dir))) do
    local rel = node.path:sub(#dir + 2)
    if prefix then
      rel = prefix .. "/" .. rel
    end
    table.insert(items, {
      file = node.path,
      rel = rel,
      title = util.title_of(node.path),
      text = rel .. " " .. (util.title_of(node.path) or ""),
    })
  end
  table.sort(items, function(a, b)
    return a.rel < b.rel
  end)
  return items
end

--- Present a list of note items, opening the chosen one.
---@param items table[]
---@param title string
local function pick_notes(items, title)
  if #items == 0 then
    return util.warn("No notes found")
  end
  local sp = snacks_picker()
  if sp then
    return sp.pick({
      title = title,
      items = items,
      format = function(item)
        return {
          { item.rel, "SnacksPickerFile" },
          { "  " },
          { item.title or "", "SnacksPickerComment" },
        }
      end,
      preview = "file",
      confirm = function(picker, item)
        picker:close()
        if item then
          require("notes").open(item.file)
        end
      end,
    })
  end

  -- Fallback: vim.ui.select (routed through snacks/dressing if present).
  vim.ui.select(items, {
    prompt = title,
    format_item = function(item)
      return item.rel .. "  —  " .. (item.title or "")
    end,
  }, function(item)
    if item then
      require("notes").open(item.file)
    end
  end)
end

--- Find notes. scope = "project" (default) or "all" (centralized projects).
---@param scope "project"|"all"|nil
function M.find(scope)
  if scope == "all" then
    local items = {}
    for _, proj in ipairs(project.all_projects()) do
      vim.list_extend(items, items_for(proj.path, proj.name))
    end
    return pick_notes(items, "Notes · all projects")
  end
  local dir = project.notes_dir()
  return pick_notes(items_for(dir), "Notes · " .. project.label())
end

--- Live-grep inside the project's notes.
function M.grep()
  local dir = project.ensure_dir()
  local sp = snacks_picker()
  if sp then
    return sp.grep({ dirs = { dir }, title = "Grep notes · " .. project.label() })
  end

  -- Fallback: ripgrep -> quickfix.
  vim.ui.input({ prompt = "Grep notes: " }, function(pattern)
    if not pattern or pattern == "" then
      return
    end
    local out = vim.fn.systemlist({ "rg", "--vimgrep", "--", pattern, dir })
    if vim.v.shell_error ~= 0 or #out == 0 then
      return util.warn("No matches")
    end
    vim.fn.setqflist({}, " ", { title = "notes grep: " .. pattern, lines = out })
    vim.cmd("copen")
  end)
end

--- Pick a centralized project, then browse its notes.
function M.switch_project()
  local projects = project.all_projects()
  if #projects == 0 then
    return util.warn("No centralized projects yet")
  end
  vim.ui.select(projects, {
    prompt = "Switch project notes:",
    format_item = function(p)
      return p.name
    end,
  }, function(p)
    if p then
      pick_notes(items_for(p.path), "Notes · " .. p.name)
    end
  end)
end

return M
