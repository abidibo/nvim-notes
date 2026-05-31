-- Load guard + user commands. Loaded once by Neovim at startup.
if vim.g.loaded_notes then
  return
end
vim.g.loaded_notes = true

local function notes()
  return require("notes")
end

local cmd = vim.api.nvim_create_user_command

cmd("Notes", function()
  notes().toggle()
end, { desc = "Toggle notes tree" })

cmd("NotesFind", function()
  notes().find()
end, { desc = "Find note (project)" })

cmd("NotesFindAll", function()
  notes().find_all()
end, { desc = "Find note (all projects)" })

cmd("NotesGrep", function()
  notes().grep()
end, { desc = "Grep notes" })

cmd("NotesCapture", function()
  notes().capture()
end, { desc = "Capture / new note" })

cmd("NotesDaily", function()
  notes().daily()
end, { desc = "Daily note" })

cmd("NotesIndex", function()
  notes().index()
end, { desc = "Project index note" })

cmd("NotesProjects", function()
  notes().switch_project()
end, { desc = "Switch project notes" })

cmd("NotesBacklinks", function()
  notes().backlinks()
end, { desc = "Backlinks to current note" })

cmd("NotesBrokenLinks", function()
  notes().broken_links()
end, { desc = "Find broken links" })
