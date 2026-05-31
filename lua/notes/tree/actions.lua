-- Buffer-local key actions for the tree panel. `attach(buf, tree)` binds them.
local M = {}

local store = require("notes.store")
local util = require("notes.util")
local config = require("notes.config")

--- Directory a new entry should be created in, given the node under the cursor.
---@param tree table
---@param node notes.Node|false|nil
---@return string
local function target_dir(tree, node)
  if not node then
    return tree.dir()
  end
  if node.type == "dir" then
    return node.path
  end
  return vim.fn.fnamemodify(node.path, ":h")
end

--- Open a note, closing the panel first when floating.
local function open_note(tree, path)
  if config.options.panel == "float" then
    tree.close()
  end
  require("notes").open(path)
end

local Actions = {}

function Actions.open(tree)
  local node = tree.node_at_cursor()
  if not node then
    return
  end
  if node.type == "dir" then
    tree.toggle_dir(node)
  else
    open_note(tree, node.path)
  end
end

function Actions.expand(tree)
  local node = tree.node_at_cursor()
  if node and node.type == "dir" then
    tree.set_collapsed(node, false)
  end
end

function Actions.collapse(tree)
  local node = tree.node_at_cursor()
  if node and node.type == "dir" then
    tree.set_collapsed(node, true)
  end
end

function Actions.new_note(tree)
  local dir = target_dir(tree, tree.node_at_cursor())
  vim.ui.input({ prompt = "New note title: " }, function(title)
    if not title or vim.trim(title) == "" then
      return
    end
    local path, err = store.create_note(dir, title)
    if not path then
      return util.error(err)
    end
    tree.refresh()
    open_note(tree, path)
  end)
end

function Actions.new_folder(tree)
  local dir = target_dir(tree, tree.node_at_cursor())
  vim.ui.input({ prompt = "New folder name: " }, function(name)
    if not name or vim.trim(name) == "" then
      return
    end
    local path, err = store.create_dir(dir, name)
    if not path then
      return util.error(err)
    end
    tree.refresh()
  end)
end

function Actions.rename(tree)
  local node = tree.node_at_cursor()
  if not node then
    return
  end
  vim.ui.input({ prompt = "Rename to: ", default = node.name }, function(name)
    if not name or vim.trim(name) == "" or name == node.name then
      return
    end
    local parent = vim.fn.fnamemodify(node.path, ":h")
    local new_path = util.join(parent, name)
    local ok, err = store.rename(node.path, new_path)
    if not ok then
      return util.error(err)
    end
    tree.refresh()
  end)
end

function Actions.delete(tree)
  local node = tree.node_at_cursor()
  if not node then
    return
  end
  local what = node.type == "dir" and ("folder '%s' and its contents"):format(node.name)
    or ("note '%s'"):format(node.name)
  local choice = vim.fn.confirm("Delete " .. what .. "?", "&Yes\n&No", 2)
  if choice ~= 1 then
    return
  end
  local ok, err = store.delete(node.path)
  if not ok then
    return util.error(err)
  end
  tree.refresh()
end

function Actions.move(tree)
  local node = tree.node_at_cursor()
  if not node then
    return
  end
  -- Offer every directory in the tree (plus the root) as a destination.
  local choices = { { label = "./ (root)", path = tree.dir() } }
  local function collect(nodes)
    for _, n in ipairs(nodes) do
      if n.type == "dir" then
        local rel = n.path:sub(#tree.dir() + 2)
        table.insert(choices, { label = rel .. "/", path = n.path })
        if n.children then
          collect(n.children)
        end
      end
    end
  end
  collect(store.scan(tree.dir()))

  vim.ui.select(choices, {
    prompt = "Move '" .. node.name .. "' to:",
    format_item = function(c)
      return c.label
    end,
  }, function(choice)
    if not choice then
      return
    end
    local ok, err = store.move(node.path, choice.path)
    if not ok then
      return util.error(err)
    end
    tree.refresh()
  end)
end

function Actions.yank_path(tree)
  local node = tree.node_at_cursor()
  if not node then
    return
  end
  vim.fn.setreg("+", node.path)
  vim.fn.setreg('"', node.path)
  util.notify("Yanked: " .. node.path)
end

function Actions.help(_)
  local lines = {
    " notes — tree panel ",
    "",
    " <CR> / o   open note / toggle folder",
    " l / h      expand / collapse folder",
    " a          new note",
    " A          new folder",
    " r          rename",
    " d          delete",
    " m          move",
    " y          yank path",
    " R          refresh",
    " q / <Esc>  close panel",
    " ?          this help",
  }
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"
  local width = 36
  local height = #lines
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = "rounded",
    title = " help ",
  })
  vim.keymap.set("n", "q", function()
    pcall(vim.api.nvim_win_close, win, true)
  end, { buffer = buf })
  vim.keymap.set("n", "<Esc>", function()
    pcall(vim.api.nvim_win_close, win, true)
  end, { buffer = buf })
end

-- suffix -> action
local BINDINGS = {
  ["<CR>"] = "open",
  ["o"] = "open",
  ["l"] = "expand",
  ["h"] = "collapse",
  ["a"] = "new_note",
  ["A"] = "new_folder",
  ["r"] = "rename",
  ["d"] = "delete",
  ["m"] = "move",
  ["y"] = "yank_path",
  ["R"] = "refresh",
  ["?"] = "help",
}

--- Bind all actions in `buf`, dispatching to the `tree` controller.
---@param buf integer
---@param tree table
function M.attach(buf, tree)
  local function map(lhs, fn)
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true, silent = true })
  end

  for lhs, name in pairs(BINDINGS) do
    if name == "refresh" then
      map(lhs, function()
        tree.refresh()
      end)
    else
      map(lhs, function()
        Actions[name](tree)
      end)
    end
  end

  map("q", function()
    tree.close()
  end)
  map("<Esc>", function()
    tree.close()
  end)
end

return M
