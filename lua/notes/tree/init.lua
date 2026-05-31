-- Tree panel controller: owns window/buffer state, renders the project's note
-- hierarchy, and wires buffer-local actions. Supports a floating window or a
-- left split, selected by config.panel.
local M = {}

local config = require("notes.config")
local project = require("notes.project")
local store = require("notes.store")
local render = require("notes.tree.render")

---@class notes.TreeState
local state = {
  buf = nil, ---@type integer|nil
  win = nil, ---@type integer|nil
  prev_win = nil, ---@type integer|nil  window to open notes in
  root = nil, ---@type string|nil
  dir = nil, ---@type string|nil
  kind = nil, ---@type string|nil
  collapsed = {}, ---@type table<string,boolean>
  line_nodes = {}, ---@type (notes.Node|false)[]
}

M.state = state

function M.is_open()
  return state.win ~= nil and vim.api.nvim_win_is_valid(state.win)
end

--- A window suitable for opening a note (the editor window, not the panel).
---@return integer|nil
function M.editor_win()
  if state.prev_win and vim.api.nvim_win_is_valid(state.prev_win) and state.prev_win ~= state.win then
    return state.prev_win
  end
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    if w ~= state.win then
      local cfg = vim.api.nvim_win_get_config(w)
      if cfg.relative == "" then -- a normal (non-floating) window
        return w
      end
    end
  end
  return nil
end

--- The node on the cursor line (or false/nil).
---@return notes.Node|false|nil
function M.node_at_cursor()
  if not M.is_open() then
    return nil
  end
  local row = vim.api.nvim_win_get_cursor(state.win)[1]
  return state.line_nodes[row]
end

function M.dir()
  return state.dir
end

--- Re-scan the notes dir and repaint, preserving cursor when possible.
function M.refresh()
  if not state.buf or not vim.api.nvim_buf_is_valid(state.buf) then
    return
  end
  local cursor = M.is_open() and vim.api.nvim_win_get_cursor(state.win) or nil

  local nodes = store.scan(state.dir)
  local lines, line_nodes, hls = render.build(nodes, state)
  state.line_nodes = line_nodes

  vim.bo[state.buf].modifiable = true
  vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
  vim.bo[state.buf].modifiable = false
  render.apply(state.buf, hls)

  if cursor and M.is_open() then
    cursor[1] = math.min(cursor[1], #lines)
    pcall(vim.api.nvim_win_set_cursor, state.win, cursor)
  end
end

local function create_buf()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].filetype = "notes-tree"
  vim.api.nvim_buf_set_name(buf, "notes://" .. (state.root or "tree"))
  require("notes.tree.actions").attach(buf, M)
  return buf
end

local function open_float(buf, title)
  local ui_w = vim.o.columns
  local ui_h = vim.o.lines
  local width = math.max(config.options.width, 50)
  width = math.min(width, ui_w - 4)
  local height = math.min(math.max(#state.line_nodes, 10), math.floor(ui_h * 0.7))
  height = math.max(height, 8)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((ui_h - height) / 2) - 1,
    col = math.floor((ui_w - width) / 2),
    style = "minimal",
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "center",
  })
  return win
end

local function open_split(buf, title)
  vim.cmd("topleft vsplit")
  local win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(win, buf)
  vim.api.nvim_win_set_width(win, config.options.width)
  vim.wo[win].winfixwidth = true
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = "no"
  vim.wo[win].winbar = title
  return win
end

function M.open()
  if M.is_open() then
    vim.api.nvim_set_current_win(state.win)
    return
  end
  state.prev_win = vim.api.nvim_get_current_win()
  state.root = project.root()
  state.dir, state.kind = project.notes_dir(state.root)
  require("notes.util").mkdirp(state.dir)

  state.buf = create_buf()
  -- Render once so float height can size to content.
  local nodes = store.scan(state.dir)
  local lines, line_nodes, hls = render.build(nodes, state)
  state.line_nodes = line_nodes
  vim.bo[state.buf].modifiable = true
  vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
  vim.bo[state.buf].modifiable = false

  local title = ("Notes  %s  [%s]"):format(project.label(state.root), state.kind)
  if config.options.panel == "split" then
    state.win = open_split(state.buf, "  " .. title)
  else
    state.win = open_float(state.buf, title)
  end

  vim.wo[state.win].cursorline = true
  vim.wo[state.win].wrap = false
  render.apply(state.buf, hls)

  -- Close panel automatically if its window is left/closed.
  vim.api.nvim_create_autocmd("WinClosed", {
    pattern = tostring(state.win),
    once = true,
    callback = function()
      state.win = nil
    end,
  })
end

function M.close()
  if M.is_open() then
    pcall(vim.api.nvim_win_close, state.win, true)
  end
  state.win = nil
  if state.buf and vim.api.nvim_buf_is_valid(state.buf) then
    pcall(vim.api.nvim_buf_delete, state.buf, { force = true })
  end
  state.buf = nil
end

function M.toggle()
  if M.is_open() then
    M.close()
  else
    M.open()
  end
end

--- Toggle a directory node's collapsed state and repaint.
---@param node notes.Node
function M.toggle_dir(node)
  if not node or node.type ~= "dir" then
    return
  end
  state.collapsed[node.path] = not state.collapsed[node.path] or nil
  M.refresh()
end

--- Set collapsed state explicitly (for l/h keys).
---@param node notes.Node
---@param collapsed boolean
function M.set_collapsed(node, collapsed)
  if not node or node.type ~= "dir" then
    return
  end
  state.collapsed[node.path] = collapsed or nil
  M.refresh()
end

return M
