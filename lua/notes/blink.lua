-- blink.cmp completion source for [[wikilinks]].
--
-- Register it in your blink.cmp config:
--   sources = {
--     default = { "lsp", "path", "snippets", "buffer", "notes" },
--     providers = {
--       notes = { module = "notes.blink", name = "Notes" },
--     },
--   }
-- It only activates inside note buffers, after you type `[[`, and inserts the
-- closing `]]` for you.
local M = {}

local Kind = vim.lsp.protocol.CompletionItemKind

--- blink calls new() once per provider.
function M.new()
  return setmetatable({}, { __index = M })
end

--- Only offer completions in note buffers. links.setup() tags them with
--- b:notes_is_note; fall back to a live check for buffers opened before setup.
function M:enabled()
  local buf = vim.api.nvim_get_current_buf()
  local v = vim.b[buf].notes_is_note
  if v == nil then
    v = require("notes.project").is_note(vim.api.nvim_buf_get_name(buf))
    vim.b[buf].notes_is_note = v
  end
  return v == true
end

function M:get_trigger_characters()
  return { "[" }
end

--- Return { start_char, query } if the cursor sits in an open `[[…`, else nil.
--- start_char is the 0-based column just after `[[`.
local function link_context()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] -- 0-based byte col of cursor
  local before = line:sub(1, col)
  local s = before:find("%[%[[^%]]*$")
  if not s then
    return nil
  end
  return s + 1, before:sub(s + 2) -- 0-based col after "[[", current query
end

function M:get_completions(_, callback)
  local empty = { is_incomplete_forward = false, is_incomplete_backward = false, items = {} }

  local start_char, _query = link_context()
  if not start_char then
    return callback(empty)
  end

  local project = require("notes.project")
  local store = require("notes.store")
  local util = require("notes.util")

  local path = vim.api.nvim_buf_get_name(0)
  local dir = project.is_note(path) and project.note_dir_of(path) or project.notes_dir()
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1 -- 0-based line
  local col = vim.api.nvim_win_get_cursor(0)[2]

  local items = {}
  for _, node in ipairs(store.flatten_notes(store.scan(dir))) do
    local rel = node.path:sub(#dir + 2):gsub("%.md$", "")
    table.insert(items, {
      label = rel,
      filterText = rel,
      kind = Kind.Reference,
      documentation = { kind = "plaintext", value = util.title_of(node.path) },
      -- Replace from just after `[[` to the cursor with `rel]]`.
      textEdit = {
        newText = rel .. "]]",
        range = {
          start = { line = row, character = start_char },
          ["end"] = { line = row, character = col },
        },
      },
    })
  end

  callback({ is_incomplete_forward = false, is_incomplete_backward = false, items = items })
end

return M
