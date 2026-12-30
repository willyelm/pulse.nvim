# Changelog

## [Unreleased]

### Changed

- add per-picker config support with initial `files` options
- add `files.open_on_directory` to open Pulse files for `nvim .`


















## [0.19.0] - 2026-12-30

### New

- add an inline diff layout and mappable hunk actions to the review

### Changed

- fix(git): don't carry the diff's gutter into a file opened from the review

## [0.18.1] - 2026-12-13

### Changed

- fix: stop running searches when Pulse closes

## [0.18.0] - 2026-12-13

### New

- add commands run from Pulse to the ':' history
- complete arguments with Neovim's cmdline completion
- show vim.ui.select menus in Pulse with the ui_select option

### Changed

- fix(input): turn off autocomplete in Pulse's input
- fix(commands): run the typed command unless a row was picked
- fix: filter :Pulse completion by what is typed and drop duplicates
- refactor: make the cmdline option a plain ':' mapping
- refactor(files): stream rg --files through pulse.stream
- refactor(live_grep): stream rg output with vim.async and vim.system
- perf(fuzzy_search): rank lines with matchfuzzypos
- refactor(files): take over directories through the directory filetype
- refactor: require Neovim 0.13 and use vim.uv directly

## [0.17.0] - 2026-11-21

### New

- open the review on the current buffer with :Pulse git_review
- review changes in a side-by-side diff tab you can edit

### Changed

- fix(git): keep the review's diff backgrounds steady across cursor and themes
- fix(diff): resolve the preview palette per draw and skip empty theme groups
- docs: list commands, navigator keys and the git review in tables
- refactor(git): expose read_blob_lines from the git view

## [0.16.1] - 2026-10-05

### Changed

- fix: update neovim version

## [0.16.0] - 2026-09-27

### New

- preview a replacement as a diff in the file's own context
- replace in its own context with rg's --replace, grouped by file
- take live grep's replace colors from the active theme
- step out of a context back to the query it was entered from
- add a replace context that only live grep's replace panel shows in

### Changed

- docs: format readme
- docs: describe live grep's glob filters and search-and-replace

## [0.15.0] - 2026-09-27

### New

- replace every match through the quickfix list and :cfdo
- limit the searched files with rg's own -g globs
- add an optional replace row under the input
- let an input start without a window and take focus from another prompt

### Changed

- docs: describe live grep's glob filters and replace
- fix(ui): keep the buftype of a buffer handed to a box section
- fix(files): stop adding a buffer autocmd every time the Files context changes
- perf(git): find the repo root from .git on disk instead of a blocking git call
- fix(git): look up a repo once whether its path ends in a slash or not

## [0.14.0] - 2026-09-24

### New

- delete a local branch, and stop a confirm+error combo from hanging the panel
- enter a branch's own history as a scoped context, like Files' folders
- hide a remote branch once it matches its local copy
- checkout a local branch, or track a remote one for the first time
- show and browse a branch's aggregate diff against where it split off
- list local and remote branches in a new Branches panel

### Changed

- perf: stop symbols from eagerly loading vim.lsp at setup(), not just first use
- docs: describe deleting a local branch
- docs: describe entering a branch's history as a scoped context
- docs: describe the Branches panel's aggregate diff and checkout actions

## [0.13.2] - 2026-09-21

### Changed

- fix(files): copy, cut and paste without cp or mv so they work on Windows
- refactor: use Neovim's own input, confirm and commit buffer instead of the custom prompt

## [0.13.1] - 2026-09-21

### Changed

- fix(files): paste folders, and mark the copied or cut row until it is pasted
- fix: keep the prompt buffer writable whatever the global default is
- fix: close the panel without an error when its source window is gone

## [0.13.0] - 2026-09-20

### New

- make the fullscreen key configurable and default it to <C-f>
- order the panels by how Neovim is usually used
- add a marks navigator for your A-Z and a-z marks

### Changed

- perf(files): count search results without building every row
- perf(git): fetch more history only when the viewport nears the end
- perf: build slow previews once the selection rests instead of on every keypress
- perf: count and locate rows without walking the whole list on every keypress
- fix: skip the debounced refresh when the panel is already closed
- fix: keep the cursor in place when the panel closes and land jumps on the exact column

## [0.12.0] - 2026-09-20

### New

- list every buffer in the Buffers panel, most recently used first

## [0.11.0] - 2026-09-19

### New

- show git's error when history or status fails to load
- show the full message and timestamp in the commit preview
- show target path in add prompt

### Changed

- fix(ui): render diffs correctly around appended, inserted and deleted lines
- fix(git): follow the panel's project directory instead of nvim's cwd
- perf(git): skip the vim.fn call when stamping absolute paths
- fix(git): restore filetype detection for commit file diffs
- fix(git): keep git's stderr out of parsed output and time out stuck calls
- refactor(git): remove dead fields and a duplicate cache assignment
- refactor(display): share the addition and deletion highlights
- refactor(files): share the open and preview labels
- refactor(git): classify the enter action once
- refactor(navigators): share the jump and preview actions
- fix(git): name the revert action after git and handle new files and renames
- fix(files): read git status from the repo root so subdirectories and worktrees work
- perf(git): skip the numstat on idle polls when nothing changed
- fix(git): report restore failures
- fix(git): detect diff preview filetype from the file name
- refactor(git): move the diff blob reader next to its only user
- fix(git): use absolute paths for status rows so open and preview work from subdirectories
- fix(git): run git from the repo root so any cwd works
- fix: format API doc
- refactor(git): rename Git Status panel to Git
- fix(git): keep status and history in sync with git
- fix(git): keep diff preview current and accurate

## [0.10.1] - 2026-07-04

### Changed

- fix(files): match file paths when searching and add tree_view flag

## [0.10.0] - 2026-07-04

### New

- switch to rg --json for regecp match highlights and parsing (#3)

### Changed

- fix: improve internals of prompt mode
- fix: correct highlight matches and share preview guards
- refactor(git): improve status highlight, run numstat concurrently and share notify

