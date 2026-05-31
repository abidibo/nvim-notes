-- Project identity + notes-directory resolution.
--
-- A "project" is the git toplevel of the current buffer's directory (falling back
-- to cwd). Where its notes live depends on config.location:
--   * "central" -> always <central_dir>/<sanitized-path>/
--   * "repo"    -> always <root>/.notes/
--   * "auto"    -> in-repo when a marker is detected in the root, else central.
local M = {}

local config = require("notes.config")
local util = require("notes.util")
local uv = vim.uv or vim.loop

-- Cache resolved notes dirs keyed by project root, so repeated calls are cheap.
---@type table<string,string>
local cache = {}
-- Cache git-root lookups keyed by query dir, to avoid re-spawning git.
---@type table<string,string>
local root_cache = {}

--- Directory of the current buffer, or cwd for unnamed buffers.
---@return string
local function buf_dir()
  local name = vim.api.nvim_buf_get_name(0)
  if name ~= "" and not name:match("^%w+://") then
    local dir = vim.fn.fnamemodify(name, ":p:h")
    if util.is_dir(dir) then
      return dir
    end
  end
  return vim.fn.getcwd()
end

--- Resolve the project root: git toplevel of `dir`, else `dir` itself.
---@param dir string|nil
---@return string
function M.root(dir)
  dir = dir or buf_dir()
  if root_cache[dir] then
    return root_cache[dir]
  end
  local r
  local out = vim.fn.systemlist({ "git", "-C", dir, "rev-parse", "--show-toplevel" })
  if vim.v.shell_error == 0 and out[1] and out[1] ~= "" and util.is_dir(out[1]) then
    r = vim.fs.normalize(out[1])
  else
    r = vim.fs.normalize(dir)
  end
  root_cache[dir] = r
  return r
end

--- Sanitize an absolute path into a single directory name for centralized storage.
--- "/home/abidibo/Web/myapp" -> "home-abidibo-Web-myapp"
---@param root string
---@return string
local function sanitize(root)
  local s = vim.fs.normalize(root)
  s = s:gsub("^/+", ""):gsub("/+$", "")
  s = s:gsub("[/\\]", "-")
  s = s:gsub("[^%w%-_.]", "_")
  if s == "" then
    s = "root"
  end
  return s
end

--- Scan the project root for any configured marker. Returns the in-repo notes dir
--- to use when one is found, otherwise nil.
---@param root string
---@return string|nil
local function detect_repo_dir(root)
  for _, marker in ipairs(config.options.repo_markers) do
    local p = util.join(root, marker)
    if util.exists(p) then
      -- An existing notes directory IS the store; any other marker opts into ".notes".
      if util.is_dir(p) and (marker == "notes" or marker == ".notes") then
        return p
      end
      return util.join(root, ".notes")
    end
  end
  return nil
end

--- The centralized base directory holding one subdir per project.
---@return string
function M.central_base()
  return vim.fs.normalize(config.options.central_dir)
end

--- Resolve (and cache) the notes directory for `root`.
---@param root string|nil
---@return string dir, "repo"|"central" kind
function M.notes_dir(root)
  root = root or M.root()
  if cache[root] then
    return cache[root].dir, cache[root].kind
  end

  local dir, kind
  local loc = config.options.location
  if loc == "repo" then
    dir, kind = util.join(root, ".notes"), "repo"
  elseif loc == "central" then
    dir, kind = util.join(M.central_base(), sanitize(root)), "central"
  else -- auto
    local repo = detect_repo_dir(root)
    if repo then
      dir, kind = repo, "repo"
    else
      dir, kind = util.join(M.central_base(), sanitize(root)), "central"
    end
  end

  cache[root] = { dir = vim.fs.normalize(dir), kind = kind }
  return cache[root].dir, cache[root].kind
end

--- Resolve the notes dir and ensure it exists on disk. Use before writing.
---@param root string|nil
---@return string dir
function M.ensure_dir(root)
  local dir = M.notes_dir(root)
  util.mkdirp(dir)
  return dir
end

--- A short display label for the current project (the root's basename).
---@param root string|nil
---@return string
function M.label(root)
  root = root or M.root()
  return vim.fn.fnamemodify(root, ":t")
end

--- List centralized projects as { name, path } for the cross-project picker.
--- (Only centralized projects are discoverable; in-repo ones live with their repos.)
---@return { name:string, path:string }[]
function M.all_projects()
  local base = M.central_base()
  local out = {}
  if not util.is_dir(base) then
    return out
  end
  local fd = uv.fs_scandir(base)
  if not fd then
    return out
  end
  while true do
    local name, t = uv.fs_scandir_next(fd)
    if not name then
      break
    end
    if t == "directory" then
      table.insert(out, { name = name, path = util.join(base, name) })
    end
  end
  table.sort(out, function(a, b)
    return a.name < b.name
  end)
  return out
end

--- Is `path` a note belonging to some project's notes dir? Used to decide whether
--- to enable link keymaps in a markdown buffer.
---@param path string|nil
---@return boolean
function M.is_note(path)
  if not path or path == "" then
    return false
  end
  path = vim.fs.normalize(path)
  if not (path:match("%.md$") or path:match("%.markdown$")) then
    return false
  end
  local base = M.central_base()
  if path:sub(1, #base + 1) == base .. "/" then
    return true
  end
  local root = M.root(vim.fn.fnamemodify(path, ":h"))
  local dir = M.notes_dir(root)
  return path:sub(1, #dir + 1) == dir .. "/"
end

--- The notes dir that contains note `path` (the root for resolving wikilinks).
---@param path string
---@return string
function M.note_dir_of(path)
  path = vim.fs.normalize(path)
  local base = M.central_base()
  if path:sub(1, #base + 1) == base .. "/" then
    local rest = path:sub(#base + 2)
    local proj = rest:match("^([^/]+)") or ""
    return util.join(base, proj)
  end
  local root = M.root(vim.fn.fnamemodify(path, ":h"))
  return (M.notes_dir(root))
end

--- Clear the resolution cache (e.g. if config.location changed at runtime).
function M.clear_cache()
  cache = {}
  root_cache = {}
end

return M
