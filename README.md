# nvim-notes

Per-project markdown notes for Neovim, organized in a hierarchy. Browse notes in a
tree panel, fuzzy-find and grep them, and capture new ones with zero friction.

- **Per-project** — each project gets its own isolated note tree.
- **Hierarchical** — notes are markdown files in nested folders.
- **Centralized or in-repo** — notes live outside your repo by default; opt a project
  into in-repo `.notes/` by dropping a marker.
- **Lightweight** — uses [snacks.nvim](https://github.com/folke/snacks.nvim) for the
  picker; everything else is native `vim.fs`/`vim.uv`.

## Requirements

- Neovim ≥ 0.10
- [snacks.nvim](https://github.com/folke/snacks.nvim) (optional, but enables the
  fuzzy-find / grep picker; without it those fall back to `vim.ui.select` / quickfix)
- A Nerd Font for the tree icons
- `ripgrep` (`rg`) for grep

## Install (lazy.nvim / LazyVim)

```lua
-- ~/.config/nvim/lua/plugins/notes.lua
return {
  dir = "/home/abidibo/Web/src/neovim/nvim-notes", -- local dev path
  dependencies = { "folke/snacks.nvim" },
  keys = { { "<leader>zn", desc = "+notes" } },
  opts = {},
}
```

## Where notes are stored

A *project* is the git toplevel of the current file (falling back to the cwd).

- **Default (centralized):** `~/.local/share/nvim/notes/<sanitized-project-path>/`.
  Private, never committed, survives `git clean`.
- **In-repo (auto):** if the project root contains any of these markers, notes live in
  the repo's `.notes/` (or an existing `notes/`) instead:
  `.notes/`, `notes/`, `.notesrc`, `.nvim-notes`, `.nvim.lua`, `.lazy.lua`, `.nvimrc`.

Force the behavior with `location = "central" | "repo" | "auto"`.

## Keymaps

All under the configurable `prefix` (default `<leader>zn`):

| Keys           | Action                          |
| -------------- | ------------------------------- |
| `<prefix>n`    | Toggle notes tree               |
| `<prefix>f`    | Find note (current project)     |
| `<prefix>F`    | Find note (all projects)        |
| `<prefix>g`    | Grep notes                      |
| `<prefix>c`    | Capture / new note              |
| `<prefix>d`    | Daily note                      |
| `<prefix>i`    | Project index note              |
| `<prefix>o`    | Open last note                  |
| `<prefix>p`    | Switch project notes            |
| `<prefix>b`    | Backlinks to current note       |
| `<prefix>x`    | Find broken links               |

### Inside the tree panel

| Key         | Action                       |
| ----------- | ---------------------------- |
| `<CR>` / `o`| Open note / toggle folder    |
| `l` / `h`   | Expand / collapse folder     |
| `a`         | New note                     |
| `A`         | New folder                   |
| `r`         | Rename                       |
| `d`         | Delete                       |
| `m`         | Move                         |
| `y`         | Yank path                    |
| `R`         | Refresh                      |
| `q` / `<Esc>`| Close panel                 |
| `?`         | Help                         |

## Capturing into folders

Notes nest in folders. Create them in the tree panel (`A`), or just type a path
when capturing — the folders are created on demand:

```
<prefix>c → "arch/storage design"  →  arch/storage-design.md   (H1: "storage design")
```

The last path segment is the note title; earlier segments become folders.

## Wikilinks

Inside a note (any markdown file under a notes dir):

- **`[[`** (insert mode) — pick a note and insert `[[relative/path]]`.
- **`gf`** (normal mode) — follow the `[[link]]` under the cursor, creating the
  note if it doesn't exist yet. Falls back to built-in `gf` when not on a link.
- **`<prefix>b`** — backlinks: every note that links to the current one (quickfix).
- **`<prefix>x`** — broken links: `[[links]]` pointing to notes that don't exist.

Links are paths relative to the notes dir without `.md`
(e.g. `[[architecture/storage-design]]`); bare basenames also resolve.

### `[[` completion: picker or blink.cmp

`links.completion` controls how `[[` completion works:

- `"picker"` (default) — a buffer-local insert-mode `[[` mapping opens a picker.
- `"blink"` — no `[[` mapping; a [blink.cmp](https://github.com/Saghen/blink.cmp)
  source provides completions inline. Register the source in your blink config:

  ```lua
  -- blink.cmp opts
  sources = {
    default = { "lsp", "path", "snippets", "buffer", "notes" },
    providers = {
      notes = { module = "notes.blink", name = "Notes" },
    },
  }
  ```
  …and set `opts.links.completion = "blink"` in the notes setup. The source only
  activates in note buffers, after `[[`, and inserts the closing `]]`.
- `"none"` — no `[[` trigger (you can still type links by hand and follow them).

## Commands

`:Notes` `:NotesFind` `:NotesFindAll` `:NotesGrep` `:NotesCapture` `:NotesDaily`
`:NotesIndex` `:NotesProjects` `:NotesBacklinks` `:NotesBrokenLinks`

## Configuration (defaults)

```lua
require("notes").setup({
  prefix   = "<leader>zn",   -- keymap group prefix; set false to wire your own
  panel    = "float",        -- "float" | "split"
  width    = 36,             -- split width / float width hint
  location = "auto",         -- "auto" | "central" | "repo"
  central_dir = vim.fn.stdpath("data") .. "/notes",
  repo_markers = {
    ".notes", "notes", ".notesrc", ".nvim-notes",
    ".nvim.lua", ".lazy.lua", ".nvimrc",
  },
  daily = { subdir = "journal", format = "%Y-%m-%d" },
  links = {
    completion = "picker", -- "picker" | "blink" | "none"
    insert_key = "[[",     -- insert-mode trigger when completion == "picker"
    follow_key = "gf",     -- normal-mode follow-link key
  },
  icons = { dir = "󰉋", dir_open = "󰝰", note = "󰈙", daily = "󰃭" },
})
```

## Roadmap

- Templates, tags/frontmatter indexing, note ↔ code (`file:line`) links
