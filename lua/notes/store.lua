-- Filesystem operations over a notes directory. Pure / UI-agnostic: callers own
-- prompting and confirmation; this module just touches disk and reports errors.
local M = {}

local util = require("notes.util")
local uv = vim.uv or vim.loop

---@class notes.Node
---@field name string        basename
---@field path string        absolute path
---@field type "dir"|"note"
---@field children notes.Node[]|nil

--- Is this a markdown note we should surface?
---@param name string
---@return boolean
local function is_md(name)
  return name:match("%.md$") ~= nil or name:match("%.markdown$") ~= nil
end

--- Recursively scan `dir` into a node tree. Markdown files + directories only.
--- Dirs sort first, then alphabetical (case-insensitive). Empty dirs are kept so
--- the user can see/manage the hierarchy.
---@param dir string
---@return notes.Node[]
function M.scan(dir)
  local nodes = {}
  local fd = uv.fs_scandir(dir)
  if not fd then
    return nodes
  end
  while true do
    local name, t = uv.fs_scandir_next(fd)
    if not name then
      break
    end
    if name:sub(1, 1) ~= "." or name == ".notes" then
      local path = util.join(dir, name)
      -- resolve symlinks / unknown types via stat
      if t == nil then
        local st = uv.fs_stat(path)
        t = st and st.type or nil
      end
      if t == "directory" then
        table.insert(nodes, {
          name = name,
          path = path,
          type = "dir",
          children = M.scan(path),
        })
      elseif t == "file" and is_md(name) then
        table.insert(nodes, { name = name, path = path, type = "note" })
      end
    end
  end

  table.sort(nodes, function(a, b)
    if a.type ~= b.type then
      return a.type == "dir"
    end
    return a.name:lower() < b.name:lower()
  end)
  return nodes
end

--- Create a markdown note inside `dir`. The input may include slashes to nest
--- the note in sub-folders, which are created on demand: "arch/storage design"
--- creates "<dir>/arch/storage-design.md" with an H1 of "storage design".
--- The last path segment becomes the title; earlier segments become folders.
--- Returns the path, or nil + reason on failure.
---@param dir string
---@param input string
---@return string|nil path, string|nil err
function M.create_note(dir, input)
  local parts = vim.split(input or "", "/", { trimempty = true })
  if #parts == 0 then
    return nil, "Empty note title"
  end
  local title = table.remove(parts)
  local target = dir
  for _, seg in ipairs(parts) do
    target = util.join(target, util.slugify(seg))
  end
  util.mkdirp(target)

  local path = util.join(target, util.slugify(title) .. ".md")
  if util.exists(path) then
    return path -- already there; just open it
  end
  local fd = io.open(path, "w")
  if not fd then
    return nil, "Could not create " .. path
  end
  fd:write("# " .. vim.trim(title) .. "\n\n")
  fd:close()
  return path
end

--- Create a subdirectory `name` under `parent`.
---@param parent string
---@param name string
---@return string|nil path, string|nil err
function M.create_dir(parent, name)
  local clean = util.slugify(name)
  local path = util.join(parent, clean)
  if util.exists(path) then
    return path
  end
  if not util.mkdirp(path) then
    return nil, "Could not create directory " .. path
  end
  return path
end

--- Rename/move a single entry to a new absolute path, creating parent dirs.
---@param path string
---@param new_path string
---@return boolean ok, string|nil err
function M.rename(path, new_path)
  if path == new_path then
    return true
  end
  if util.exists(new_path) then
    return false, "Target already exists: " .. new_path
  end
  util.mkdirp(vim.fn.fnamemodify(new_path, ":h"))
  local ok, err = uv.fs_rename(path, new_path)
  if not ok then
    return false, err or ("Could not rename " .. path)
  end
  return true
end

--- Move an entry into `dst_dir`, keeping its basename.
---@param path string
---@param dst_dir string
---@return boolean ok, string|nil err
function M.move(path, dst_dir)
  local base = vim.fn.fnamemodify(path, ":t")
  return M.rename(path, util.join(dst_dir, base))
end

--- Delete a file or (recursively) a directory.
---@param path string
---@return boolean ok, string|nil err
function M.delete(path)
  local st = uv.fs_stat(path)
  if not st then
    return true
  end
  if st.type == "directory" then
    local ok = vim.fn.delete(path, "rf")
    if ok ~= 0 then
      return false, "Could not delete directory " .. path
    end
    return true
  end
  local ok, err = uv.fs_unlink(path)
  if not ok then
    return false, err or ("Could not delete " .. path)
  end
  return true
end

--- Flatten a node tree into a list of note nodes (for pickers).
---@param nodes notes.Node[]
---@param acc notes.Node[]|nil
---@return notes.Node[]
function M.flatten_notes(nodes, acc)
  acc = acc or {}
  for _, n in ipairs(nodes) do
    if n.type == "note" then
      table.insert(acc, n)
    elseif n.children then
      M.flatten_notes(n.children, acc)
    end
  end
  return acc
end

return M
