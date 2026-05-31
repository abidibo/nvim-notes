-- Wikilinks: [[note]] completion, follow-link, backlinks, and broken-link checks.
-- Links are paths relative to the project's notes dir, without the .md extension,
-- e.g. [[architecture/storage-design]]. Bare basenames (e.g. [[storage-design]])
-- also resolve, so hand-written links keep working.
local M = {}

local project = require("notes.project")
local store = require("notes.store")
local util = require("notes.util")

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

--- The notes dir for the current buffer, or the active project's notes dir.
---@return string
local function current_dir()
  local path = vim.api.nvim_buf_get_name(0)
  if project.is_note(path) then
    return project.note_dir_of(path)
  end
  return project.notes_dir()
end

--- The [[target]] under the cursor on the current line, or nil.
---@return string|nil
function M.link_under_cursor()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1 -- 1-based
  for s, content, e in line:gmatch("()%[%[(.-)%]%]()") do
    if col >= s and col < e then
      return vim.trim(content)
    end
  end
  return nil
end

--- Resolve a link target to an absolute note path within `dir`.
--- Tries the literal relative path first, then any note whose basename matches.
---@param dir string
---@param target string
---@return string path, boolean exists
local function resolve(dir, target)
  target = target:gsub("%.md$", "")
  local direct = util.join(dir, target .. ".md")
  if util.exists(direct) then
    return direct, true
  end
  -- fall back to a basename match anywhere in the tree
  local base = vim.fn.fnamemodify(target, ":t")
  for _, node in ipairs(store.flatten_notes(store.scan(dir))) do
    if vim.fn.fnamemodify(node.path, ":t:r") == base then
      return node.path, true
    end
  end
  return direct, false -- doesn't exist yet; `direct` is where we'd create it
end

--- Insert text at the cursor and stay in insert mode after it.
---@param text string
local function insert_at_cursor(text)
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  vim.api.nvim_buf_set_text(0, row - 1, col, row - 1, col, { text })
  vim.api.nvim_win_set_cursor(0, { row, col + #text })
  vim.cmd("startinsert")
end

----------------------------------------------------------------------
-- Public actions
----------------------------------------------------------------------

--- Pick a note and insert a [[link]] to it at the cursor (insert mode).
function M.insert_link()
  local dir = current_dir()
  local items = {}
  for _, node in ipairs(store.flatten_notes(store.scan(dir))) do
    local rel = node.path:sub(#dir + 2):gsub("%.md$", "")
    table.insert(items, { rel = rel, title = util.title_of(node.path) })
  end
  if #items == 0 then
    util.warn("No notes to link to")
    return
  end
  table.sort(items, function(a, b)
    return a.rel < b.rel
  end)

  local function choose(item)
    if item then
      insert_at_cursor("[[" .. item.rel .. "]]")
    end
  end

  local ok, snacks = pcall(require, "snacks")
  if ok and snacks.picker then
    snacks.picker.pick({
      title = "Link to note",
      items = items,
      format = function(item)
        return { { item.rel, "SnacksPickerFile" }, { "  " }, { item.title or "", "SnacksPickerComment" } }
      end,
      confirm = function(picker, item)
        picker:close()
        choose(item)
      end,
    })
  else
    vim.ui.select(items, {
      prompt = "Link to note:",
      format_item = function(item)
        return item.rel .. "  —  " .. (item.title or "")
      end,
    }, choose)
  end
end

--- Follow the [[link]] under the cursor, creating the note if it doesn't exist.
--- Falls back to the built-in `gf` when there's no link under the cursor.
function M.follow()
  local target = M.link_under_cursor()
  if not target then
    pcall(vim.cmd, "normal! gf")
    return
  end
  local dir = current_dir()
  local path, exists = resolve(dir, target)
  if not exists then
    util.mkdirp(vim.fn.fnamemodify(path, ":h"))
    local fd = io.open(path, "w")
    if fd then
      fd:write("# " .. vim.fn.fnamemodify(path, ":t:r") .. "\n\n")
      fd:close()
      util.notify("Created " .. target)
    end
  end
  require("notes").open(path)
end

--- Put `items` into the quickfix list and open it.
---@param items table[]
---@param title string
local function to_quickfix(items, title)
  if #items == 0 then
    util.notify("No results: " .. title)
    return
  end
  vim.fn.setqflist(items, " ")
  vim.fn.setqflist({}, "a", { title = title })
  vim.cmd("copen")
end

--- Find every note that links TO the current note (greps for [[this]]).
function M.backlinks()
  local path = vim.api.nvim_buf_get_name(0)
  if not project.is_note(path) then
    util.warn("Not a note buffer")
    return
  end
  local dir = project.note_dir_of(path)
  local rel = path:sub(#dir + 2):gsub("%.md$", "")
  local base = vim.fn.fnamemodify(rel, ":t")
  -- match [[base]], [[any/path/base]], or [[...base.md]]
  local esc = base:gsub("[%.%+%-%*%?%(%)%[%]%{%}%^%$|\\]", "\\%0")
  local pattern = "\\[\\[([^\\]]*/)?" .. esc .. "(\\.md)?\\]\\]"

  local out = vim.fn.systemlist({ "rg", "--vimgrep", "-e", pattern, dir })
  local items = {}
  for _, l in ipairs(out) do
    local f, lnum, col, text = l:match("^(.-):(%d+):(%d+):(.*)$")
    if f and f ~= path then -- skip self-references
      table.insert(items, { filename = f, lnum = tonumber(lnum), col = tonumber(col), text = vim.trim(text) })
    end
  end
  to_quickfix(items, "Backlinks: " .. base)
end

--- Scan all notes and list links that point to non-existent notes.
function M.broken_links()
  local dir = current_dir()
  local notes = store.flatten_notes(store.scan(dir))
  -- existing targets: both relative path and bare basename
  local exists = {}
  for _, n in ipairs(notes) do
    local rel = n.path:sub(#dir + 2):gsub("%.md$", "")
    exists[rel] = true
    exists[vim.fn.fnamemodify(rel, ":t")] = true
  end

  local items = {}
  for _, n in ipairs(notes) do
    local lnum = 0
    for line in io.lines(n.path) do
      lnum = lnum + 1
      for content in line:gmatch("%[%[(.-)%]%]") do
        local t = content:gsub("%.md$", "")
        if not exists[t] and not exists[vim.fn.fnamemodify(t, ":t")] then
          table.insert(items, {
            filename = n.path,
            lnum = lnum,
            text = "broken link: [[" .. content .. "]]",
          })
        end
      end
    end
  end
  to_quickfix(items, "Broken links")
end

----------------------------------------------------------------------
-- Wiring
----------------------------------------------------------------------

--- Install the autocmd that adds buffer-local link keymaps to note buffers.
--- Honors config.links: the [[ picker mapping is only added when
--- completion == "picker"; with "blink" the blink.cmp source handles it instead.
function M.setup()
  local cfg = require("notes.config").options.links or {}
  local grp = vim.api.nvim_create_augroup("NotesLinks", { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = grp,
    pattern = { "markdown", "markdown.mdx" },
    callback = function(ev)
      local path = vim.api.nvim_buf_get_name(ev.buf)
      if not project.is_note(path) then
        return
      end
      -- mark the buffer so the blink source can cheaply gate on it
      vim.b[ev.buf].notes_is_note = true

      local function map(mode, lhs, fn, desc)
        if lhs then
          vim.keymap.set(mode, lhs, fn, { buffer = ev.buf, silent = true, desc = desc })
        end
      end

      if cfg.completion == "picker" then
        map("i", cfg.insert_key, M.insert_link, "Insert note link")
      end
      map("n", cfg.follow_key, M.follow, "Follow note link")
    end,
  })
end

return M
