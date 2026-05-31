-- Turn a scanned node tree into buffer lines + highlights for the panel.
local M = {}

local config = require("notes.config")

local NS = vim.api.nvim_create_namespace("notes_tree")

-- Default highlight groups, linked so colorschemes drive them. `default = true`
-- means a user override always wins.
local function ensure_hl()
  local set = function(name, link)
    vim.api.nvim_set_hl(0, name, { link = link, default = true })
  end
  set("NotesDir", "Directory")
  set("NotesDirIcon", "Directory")
  set("NotesNote", "Normal")
  set("NotesNoteIcon", "Function")
  set("NotesDaily", "Special")
end

---@param name string
---@return boolean
local function looks_daily(name)
  return name:match("^%d%d%d%d%-%d%d%-%d%d") ~= nil
end

--- Build render data from a node tree.
---@param nodes notes.Node[]
---@param state { collapsed: table<string,boolean> }
---@return string[] lines, notes.Node[] line_nodes, table[] highlights
function M.build(nodes, state)
  ensure_hl()
  local icons = config.options.icons
  local lines, line_nodes, hls = {}, {}, {}

  local function walk(list, depth)
    for _, node in ipairs(list) do
      local indent = string.rep("  ", depth)
      local icon, icon_hl, text_hl
      if node.type == "dir" then
        local open = not state.collapsed[node.path]
        icon = open and icons.dir_open or icons.dir
        icon_hl, text_hl = "NotesDirIcon", "NotesDir"
      else
        local daily = looks_daily(node.name)
        icon = daily and icons.daily or icons.note
        icon_hl = daily and "NotesDaily" or "NotesNoteIcon"
        text_hl = daily and "NotesDaily" or "NotesNote"
      end

      local label = node.type == "dir" and (node.name .. "/") or node.name
      local line = indent .. icon .. " " .. label
      table.insert(lines, line)
      table.insert(line_nodes, node)

      local row = #lines - 1 -- 0-based for extmarks
      local icol = #indent
      table.insert(hls, { row, icol, icol + #icon, icon_hl })
      table.insert(hls, { row, icol + #icon + 1, #line, text_hl })

      if node.type == "dir" and not state.collapsed[node.path] and node.children then
        walk(node.children, depth + 1)
      end
    end
  end

  walk(nodes, 0)

  if #lines == 0 then
    lines = { "  (empty — press 'a' to add a note)" }
    line_nodes = { false }
  end

  return lines, line_nodes, hls
end

--- Paint highlights produced by build() into `buf`.
---@param buf integer
---@param hls table[]
function M.apply(buf, hls)
  vim.api.nvim_buf_clear_namespace(buf, NS, 0, -1)
  for _, h in ipairs(hls) do
    local row, cs, ce, group = h[1], h[2], h[3], h[4]
    pcall(vim.api.nvim_buf_set_extmark, buf, NS, row, cs, {
      end_col = ce,
      hl_group = group,
    })
  end
end

return M
