-- Small, dependency-free helpers shared across the plugin.
local M = {}

local uv = vim.uv or vim.loop

--- Notify with the plugin title. Falls back to vim.notify when snacks is absent.
---@param msg string
---@param level integer|nil  vim.log.levels.* (default INFO)
function M.notify(msg, level)
  level = level or vim.log.levels.INFO
  vim.notify(msg, level, { title = "notes" })
end

function M.warn(msg)
  M.notify(msg, vim.log.levels.WARN)
end

function M.error(msg)
  M.notify(msg, vim.log.levels.ERROR)
end

--- Turn an arbitrary title into a filesystem-safe slug.
---@param title string
---@return string
function M.slugify(title)
  local s = vim.trim(title or "")
  s = s:lower()
  s = s:gsub("[^%w%s%-_]", "") -- drop punctuation
  s = s:gsub("%s+", "-") -- spaces -> dashes
  s = s:gsub("%-+", "-") -- collapse dashes
  s = s:gsub("^%-+", ""):gsub("%-+$", "")
  if s == "" then
    s = "untitled-" .. os.date("%Y%m%d-%H%M%S")
  end
  return s
end

--- Path of a file/dir exists?
---@param path string
---@return boolean
function M.exists(path)
  return uv.fs_stat(path) ~= nil
end

---@param path string
---@return boolean
function M.is_dir(path)
  local st = uv.fs_stat(path)
  return st ~= nil and st.type == "directory"
end

--- Recursively create a directory (like `mkdir -p`). Returns true on success.
---@param path string
---@return boolean
function M.mkdirp(path)
  if M.is_dir(path) then
    return true
  end
  local ok = vim.fn.mkdir(path, "p")
  return ok == 1
end

--- Read the first markdown heading ("# Title") of a file, else its basename.
---@param path string
---@return string
function M.title_of(path)
  local fd = io.open(path, "r")
  if fd then
    -- only scan the first handful of lines for a heading
    for _ = 1, 10 do
      local line = fd:read("*l")
      if not line then
        break
      end
      local h = line:match("^#%s+(.+)$")
      if h then
        fd:close()
        return vim.trim(h)
      end
    end
    fd:close()
  end
  return vim.fn.fnamemodify(path, ":t:r")
end

--- Join path segments with the OS separator.
function M.join(...)
  return table.concat({ ... }, "/")
end

return M
