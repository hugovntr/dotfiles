<!--toc:start-->

- [Reloading the config](#reloading-the-config)
- [0. Prerequisites](#0-prerequisites)
  - [0.1 Neovim](#01-neovim)
- [1. Foundation](#1-foundation)
  - [1.1 Layout](#11-layout)
  - [1.2 Leader and basics](#12-leader-and-basics)
  - [1.3 Look of the buffer](#13-look-of-the-buffer)
  - [1.4 Search, files, undo](#14-search-files-undo)
  - [1.5 Splits and fold](#15-splits-and-fold)
  - [1.6 Messages](#16-messages)
  - [1.7 Autocmds](#17-autocmds)
  - [1.8 Core keymaps](#18-core-keymaps)
- [2. Look & feel](#2-look-feel)
  - [2.1 Colorscheme](#21-colorscheme)
  - [2.2 Icons](#22-icons)
  - [2.3 Tabline](#23-tabline)
  - [2.4 Buffer navigation](#24-buffer-navigation)
  - [2.5 Statusline](#25-statusline)
  - [2.6 Snacks](#26-snacks)
  - [2.7 Floating Inputs](#27-floating-inputs)
  - [2.8 Dashboard](#28-dashboard)
- [3. Navigating](#3-navigating)
  - [3.1 Picker](#31-picker)
  - [3.2 File explorer](#32-file-explorer)
  - [3.3 Session management](#33-session-management)
- [4. Syntax](#4-syntax)
  - [4.1 Treesitter](#41-treesitter)
  - [4.2 Small highlights](#42-small-highlights)
- [5. Code](#5-code)
  - [5.1 Language servers](#51-language-servers)
  - [5.2 LSP Keymaps](#52-lsp-keymaps)
  - [5.3 Diagnostics](#53-diagnostics)
  - [5.4 Completion](#54-completion)
  - [5.5 Mini goodies](#55-mini-goodies)
  - [5.6 Formatting](#56-formatting)
- [6. AI and Agentic workflows](#6-ai-and-agentic-workflows)
  - [6.1 Copy paths for agents](#61-copy-paths-for-agents)
  - [6.2 Helper keymaps](#62-helper-keymaps)
- [7. Markdown authoring](#7-markdown-authoring)
  - [7.1 Keys](#71-keys)

<!--toc:end-->

- Read the spec and implement only the step I name. Add nothing beyond it.
- Check you work lightly:
  - Neovim starts without errors: `NVIM_APPNAME=nvim-new nvim --headless +qa`
  - New keymaps exist: `:verbose map <key>`
- Don't build test projects or drive the UI. I check the behavior myself after the restart.
- Don't automatically commit your changes.

## Reloading the config

To reload neovim, use the `:restart` command.

- Neovim restarts in the same terminal and restores the windows, tabs, and buffers.
- Save first with `:wa`. Unsaved buffers block the restart.
  - Or use `:restart +qall!` to discard them.
- After a step that adds a plugin, `vim.pack` shows an install prompt. Confirm it.

## 0. Prerequisites

### 0.1 Neovim

- Neovim **0.13** or newer.
  - The config relies on built-ins that landed in **0.13**: `vim.pack`, `vim.lsp.enable`, and the ui2 message UI.

## 1. Foundation

### 1.1 Layout

- `~/.dotfiles/nvim/.config/nvim-new/` is the config root folder.
  - `init.lua`: enables `vim.loader` for faster startup, then requires these files directly, in order:
    1. `hugo.utils`, assigned to the global `Hugo`
    1. `hugo.config.options`, `.keymaps`, `.autocmds`, `.commands`, `.markdown`
    1. `hugo.plugins`
  - `lua/hugo/`: configuration lives there
    - `utils/`: shared utilities
      - `init.lua`: returns a table of helper modules, empty at the beginning. Later steps might add modules like `utils/editor.lua`, exposed as `editor`.
    - `config/`: plain Neovim settings, one file per name above
    - `plugins/`
      - `init.lua`: installs every plugin in on `vim.pack.add` call, then require each group file
      - Each plugin group gets its own file next to it (i.e.: `ui.lua`, `code.lua`), which configures its plugins with `require("<plugin>").setup({...})`.
      - `keymaps.lua`: every keymap that uses a plugin, required last so all plugins are set up first. Group files hold no keymaps.

Lua files are formatted by `stylua` with its default settings

### 1.2 Leader and basics

- Leader and local leader are bound to `Space`
- Mouse is `off`. Keyboard-only setup.
- Clipboard is `unnamedplus`
- Indentation is **2** spaces:
  - `tabstop`, `shiftwidth`, and `softtabstop` are **2**
  - `expandtab` and `smartindent` are **on**
- `-` counts as part of a word, so `foo-bar` is one word:
  - Fits kebab-case names

### 1.3 Look of the buffer

- Hybrid line number: `number` + `relativenumber` so the cursor line shows its real number but the above and below shows their position relative to the cursor.
- `cursorline` is **on**. No wrap, scroll y offset is **10**, and x offset is **8**.
- `signcolumn` is **always on**.
  - Text doesn't jump when git or diagnostic marks appear.
- `cmdheight` is **0** and one global status line (`laststatus` = **3**).
  - Maximize vertical space
- **Rounded** borders on every float (`winborder`)
- Pop-up menu:
  - At most **10** rows
- Matching brackets flash (`showmatch` on, `matchtime` 2).
- `title` is **on**
- Diagonal `/` fill in the empty diff areas.

### 1.4 Search, files, undo

- `ignorecase` and `smartcase` are **on**: case-insensitive until a capital letter is typed.
- `path` adds `**`, so `:find` searches subfolders.
- `:` completion:
  - `wildmode` is `longest:full,full`
  - `wildignore` skips `*/node_modules/*`, `*.o`, `*.obj`, `*.pyc`, `*/*venv/*` and other common dependencies aggregators
- `swapfile` and `writebackup` are turned off
- Persistent undo is on and lives in `~/.cache/nvim/undodir`
  - Undo survives closing the file.
- Snappier timings:
  - `updatetime`: 300
  - `timeoutlen`: 500
  - `ttimeoutlen`: 0
    - Faster `CursorHold` events, and key sequences resolve without lag.

### 1.5 Splits and fold

- New vertical splits open to the **right** of the current buffer.
- New horizontal splits open **below** of the current buffer.
- Folds come from **Treesitter** with `foldlevel` **99**:
  - Everything starts unfolded, and folds can still be closed by syntax

### 1.6 Messages

Neovim 0.12 experimental **ui2** handles messages. It's turned on at the end of `config/options.lua`.

- Short messages: a corner popup up to **30%** of the screen height, gone after **5 seconds**.
- Long output (errors, `:ls`, `:verbose`, shell commands, progress): a scrollable page up to **half** the screen.
- Search count, search pattern, completion, `:` completion list, and confirm prompts stay in the command line.
- Output of a command goes to the command line too, whatever its kind.
  - It expands over the bottom of the screen until the next key.
  - `Enter` moves it into a page.

`tiny-cmdline.nvim` shows the `:` command line as a floating box, centered horizontally, **20%** from the bottom. It's set up in `plugins/ui.lua`

### 1.7 Autocmds

- Yanked text flashes briefly.
- Only the active window shows the cursor line.

### 1.8 Core keymaps

| Keys                                        | Action                                                                  |
| ------------------------------------------- | ----------------------------------------------------------------------- |
| `dw`                                        | Delete the word forward without copying                                 |
| `db`                                        | Delete the word backwards without copying                               |
| `dd`                                        | Delete without copying                                                  |
| `x`                                         | Original behavior for `d`                                               |
| `xx`                                        | Original behavior for `dd`                                              |
| `d`                                         | Delete without copying                                                  |
| `cw`                                        | Change word without copying                                             |
| `+` / `-`                                   | Increment and decrement numbers                                         |
| `sd`                                        | Open vertical split                                                     |
| `sf`                                        | Open horizontal split                                                   |
| `sq`                                        | Close current split but keep the buffer open                            |
| `<M-BS>`                                    | `<C-W>`: Delete previous word in insert mode                            |
| `<M-l`                                      | Move line down by 1                                                     |
| `<M-k>`                                     | Move line up by 1                                                       |
| `<M-s>`                                     | Save buffer                                                             |
| `L`                                         | Move selected line (in visual mode) down by 1                           |
| `K`                                         | Move selected line (in visual mode) up by 1                             |
| `l`                                         | Display line navigation down / Down in every other mode (except insert) |
| `k`                                         | Display line navigation up / Up in every other mode (except insert)     |
| `j`                                         | Left in every mode (except insert)                                      |
| `m`                                         | Right in every mode (except insert)                                     |
| `kl`                                        | Exit insert mode                                                        |
| `<esc><esc>`                                | Clear highlights                                                        |
| `Ctrl+d` (normal, visual, operator-pending) | Select parent treesitter node or outer incremental lsp selection        |
| `-` (visual mode only)                      | Select child treesitter node or inner decremental lsp selection         |

- Due to my AZERTY layout, and habits of positioning my hands, HJKL becomes JKLM.

## 2. Look & feel

### 2.1 Colorscheme

- In `~/.dotfiles/nvim/.config/nvim/lua/` you will find my "atypical" colorscheme. I want you to copy and paste it here.
  - This custom configuration includes a custom `unified` plugin that you will have to load.
- The background **must** be **transparent**

### 2.2 Icons

- `mini.icons` with a mocking configuration from `nvim-web-devicons` to only have a single icon source for all plugins.

### 2.3 Tabline

A fully custom tabline in `plugins/tabline.lua`

- Minimalist design
  - Buffer icon (via `mini.icons`)
  - Filename
  - Unsaved indicator (simple green dot)
- Active buffer with have a white text and the icon will match the color of the filetype
- Inactive buffer with have the icon and the text dimmed
- Names longer than **20** characters will be cut to **17** and an ellipsis will be added at the end
- Full list of buffers shown on every split.
- Buffers with the same filename gets prefixed by their parent directory, which stays dimmed whenever the buffer is active.
- **4** spaces act as a separator between items
- A **2** space x-padding around the global tabline

### 2.4 Buffer navigation

- Navigation between open buffers is done via `<C-p>`/`<C-n>`
- Navigation between splits is done using `mrjones2014/smart-splits.nvim`:

| Keys      | Action              |
| --------- | ------------------- |
| `<C-j>`   | `move_cursor_left`  |
| `Ctrl+k`  | `move_cursor_up`    |
| `Ctrl+l`  | `move_cursor_down`  |
| `Ctrl+m`  | `move_cursor_right` |
| `<C-M-j>` | `resize_left`       |
| `<C-M-k>` | `resize_up`         |
| `<C-M-l>` | `resize_down`       |
| `<C-M-m>` | `resize_right`      |

- `sunaku/tmux-navigate`: navigate seamlessly between neovim and tmux panes

### 2.5 Statusline

A fully customized statusline in `plugins/statusline.lua`

- Left:

  - Mode indicator: (`I` for inset, `N` for normal, `V` for visual). Bold text
    - Insert mode = `green` / `#aaed36`
    - Normal mode = `#ffdd00`
    - Visual mode = `red` / `#ff3365`
  - Active file name
    - Bold and white
    - Unsaved indicator (similar to tabline) right after the name
  - File parent path relative to the `cwd`, prefixed with ` ` icon.
    - dimmed gray
    - example: ` lua/hugo/config` for the file `./lua/hugo/config/keymaps.lua`
    - never truncate the path
  - Diagnostics
  - Git branch (if any). Bold, same highlight group has normal mode (yellow)
  - Expected layout: `[Mode] [Active filename+Unsaved indicator] [File path] [Diagnostics] [Git branch]`
    - Example: ` N  SPECS.md ●   .dotfiles/nvim/.config/nvim-new  [Diag]  feat/nvim-new`

- Right:

  - Macro recording: ` ` icon with `ErrorMsg` highlight, showing the register it is recording to on the right.
  - Attached LSPs
    - Comma separated list (with spaces)
    - dimmed gray
  - File type with prefix icon, same highlight group as normal mode

### 2.6 Snacks

`snacks.nvim` provides various quality of life improvements.

- `image`: enabled. To display image using the Kitty protocol inside Neovim
- `indent`: enabled with scope and chunk at priority 200, and `only_current` set to true for both. Chunk's arrow char `─`
- `statuscolumn`: enabled with `mark,sign` on the left, and `fold,git` on the right. Folds are open by default with `git_hl` **on**
- Smooth scrolling is **off** by default. Scrolling should feel instant.

| Keys | Action                                                                     |
| ---- | -------------------------------------------------------------------------- |
| `qq` | Delete a buffer without disrupting the layout (using `Snacks.bufdelete()`) |

Later steps will activate other `snacks` integrations.

### 2.7 Floating Inputs

- Every float input should start in normal mode:
  - Things like `Snacks.picker`, lsp source code actions, ...
  - The input box should automatically be in normal mode so it can easily be closed with a simple `<Esc>` press.
  - Entering in `Insert` mode is done just like regular, by pressing `i`
- Navigating inside a floater should be exactly like regular:
  - `k` goes up
  - `l` goes down (default is `j`)

### 2.8 Dashboard

- Uses `snacks.nvim` dashboard with 80 width
- Active sections:
  - Keys: gap 1, padding 1.
  - Recent files: `  ` icon, indent 2, padding 1
  - Projects: ` ` icon, indent 2, padding 1
  - Git Status: ` ` icon, indent 2, padding 1, height 5, cache TTL of 5 minutes (`ttl = 5 * 60`; not a command timeout).
  - Startup

## 3. Navigating

### 3.1 Picker

`snacks.nvim` picker.

| Keys         | Action                                             | Notes                                                                                                |
| ------------ | -------------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| `<leader>sf` | Search files, including hidden ones                | Dotfiles like `.github/` and `.env.example` are part of actual projects so they should be searchable |
| `<leader>sg` | Search in files using grep, including hidden files |                                                                                                      |
| `<leader>sr` | Search recent files/buffers                        |                                                                                                      |
| `<leader>sd` | List diagnostics                                   |                                                                                                      |
| `<leader>ds` | Search document symbols                            |                                                                                                      |
| `<leader>ws` | Search workspace symbols                           |                                                                                                      |
| `<leader>n`  | Shows notifications history                        |                                                                                                      |
| `<leader>b`  | List open buffers                                  |                                                                                                      |

### 3.2 File explorer

`oil.nvim` replaces netrw and shows hidden files.

- Columns include, in order:
  1. Icon (via `mini.icons`)
  1. Size (dimmed gray)
  1. Modified time (dimmed gray)
- Renaming of moving a file asks the LSP to update imports and saves those edits automatically
- At most **180** wide, **24** height with rounded corners
- No line number but an edge padding of 2 space characters
- `../` directory is hidden

| Keys            | Action                                              |
| --------------- | --------------------------------------------------- |
| `Ctrl+e`        | Opens oil as a centered float with **live preview** |
| `Ctrl+e` or `q` | Closes oil                                          |
| `-`             | Goes to parent directory                            |

### 3.3 Session management

- Uses `folke/persistence.nvim` to save sessions on exit and restore them.
- Shares the previous config's session directory, `~/.local/state/nvim/sessions/`, so existing sessions remain available.
- In the Snacks dashboard, `s` restores the current directory's session.
- The `s` mapping is buffer-local to the dashboard and is not active in other buffers or modes.

## 4. Syntax

### 4.1 Treesitter

- Using `nvim-treesitter` on the main branch
- Ensure the following parsers are installed:
  - bash
  - c
  - html, htmldjango
  - lua, luadoc
  - go
  - markdown, markdown_inline
  - vim, vimdoc
  - python
  - javascript, typescript, tsx
  - json
  - dockerfile
  - yaml, toml
- A FileType autocmd starts highlighting and Treesitter indent whenever a parser exists.
- nvim-treesitter (main) keeps its queries under `runtime/queries/`, but vim.pack puts the plugin root on the runtimepath and Neovim resolves queries at `<runtimepath>/queries/`. `treesitter.lua` appends the plugin's `runtime/` to the runtimepath (guarded) so the indent queries resolve; otherwise `get_indent()` returns 0 and Treesitter indent silently does nothing (the `indentexpr` overrides `smartindent`, so there is no fallback).
- `:TSUpdate` runs when the `PackChanged` event is triggered. Parsers stay in sync with the plugin version.
- Text objects improvements using `nvim-treesitter/nvim-treesitter-textobjects`, pinned to the `main` branch
  - Select mappings: `a=`/`i=` (assignment outer/inner), `j=`/`m=` (assignment lhs/rhs), `aa`/`ia` (parameter outer/inner), and `ac`/`ic` (conditional outer/inner), with lookahead enabled
  - Swap mappings: `<leader>na`/`<leader>pa` (parameters next/previous) and `<leader>nm`/`<leader>pm` (functions next/previous)

### 4.2 Small highlights

- `todo-comments.nvim` highlights `TODO`, `FIX`, `WARN`, ... With its default settings
- `nvim-highlight-colors` paints hex, rgb, hsl, ANSI, and CSS variable colors as background. Tailwind is **off**.
  - Neovim's LSP document colors are turned off, so colors aren't painted twice.

## 5. Code

### 5.1 Language servers

`Mason` and `mason-tool-installer` install on start, and never auto-update the following servers:

- astro-language-server
- biome
- clangd
- css-lsp
- emmet-language-server
- eslint-lsp
- gopls
- html-lsp
- json-lsp
- ltex-ls-plus
- lua-language-server
- marksman
- pyright
- roslyn
- ruff
- rust-analyzer
- shfmt
- stylua
- tailwindcss-language-server
- tree-sitter-cli
- vtsls
- yaml-language-server

`Mason` registries are as follows:

- `github:mason-org/mason-registry`
- `github:Crashdummyy/mason-registry`

`nvim-lspconfig` supplies defaults. Roslyn uses `seblyng/roslyn.nvim` with the Mason `roslyn` package and `filewatching = "roslyn"`; its server name is `roslyn`.

- Servers are turned on with `vim.lsp.enable`
- Every server gets file-rename support (`didRename`/`willRename`)
- Custom configurations for some LSP servers can be copied from `~/.dotfiles/nvim/.config/nvim/after/` into `~/.dotfiles/nvim/.config/nvim-new/after/`:
  - Neovim autoloads `after/*` files, so no need to require them anywhere
- `b0o/schemastore.nvim` is used to get JSON schemas LSP; catalogs are loaded on demand when `jsonls`/`yamlls` clients start, not during startup config resolution

### 5.2 LSP Keymaps

| Keys                     | Action                                                                                              |
| ------------------------ | --------------------------------------------------------------------------------------------------- |
| `gd`                     | Go to definition                                                                                    |
| `gD`                     | Go to declaration                                                                                   |
| `gy`                     | Go to type definition                                                                               |
| `gr`                     | List references                                                                                     |
| `gi`                     | Go to the source definition in TypeScript, the implementation in other language (skips the `.d.ts`) |
| `K`                      | Shows hover docs                                                                                    |
| `gK` / `Ctrl+k` (insert) | Shows signature help                                                                                |
| `<leader>ca`, `ss`       | Show code actions                                                                                   |
| `<leader>rn`             | Rename the symbol                                                                                   |
| `<leader>fm`             | Format now                                                                                          |
| `<leader>cl`             | Shows LSP Info                                                                                      |

### 5.3 Diagnostics

- Underlined, not updated while typing, sorted by severity
- Inline text: `● message`, with the source only when there are several
- Gutter icons come from the shared icon set.

For example, typing `const x: number = "a"` in a typescript file:

- The error is underlined, with `● Type 'string' is not assignable ...` inline, and the gutter contains the icon.
- The line also has a "never read" hint, but the gutter shows the error icon, since they are sorted by severity.

### 5.4 Completion

`blink.cmp`, latest version

- Default sources, in order: `lsp`, `path`, `snippets`, `buffer`
- `nerd_font_variant = 'mono'`
- fuzzy implementation using rust with warning, downloading the pre-built binaries.
  - Sorting order: `score`, `emmet_ls`, `sort_text`
    - Ensure that emmet is considered as a completion, but after other LSP
- Every LSP from 5.1 gets blink's completion capabilities.
- Auto-brackets after functions.
- Docs pop up after **200 ms**.
- Menu items are colorized by Treesitter, with kind icons from the shared icon set.
- Ghost text is **off**
- In the command line, the menu opens by itself for `:` commands only, with nothing preselected
- **Enter** does not auto-accept the suggestion

| Keys     | Action                      |
| -------- | --------------------------- |
| `Ctrl+n` | Select next suggestion      |
| `Ctrl+p` | Select previous suggestion  |
| `Tab`    | Select and accept, fallback |
| `Ctrl+f` | Snippet forward, fallback   |
| `Ctrl+b` | Snippet backward, fallback  |

### 5.5 Mini goodies

- `mini.pairs` with defaults, in insert and command mode
- `mini.ai` for better around/inside text objects editing. With `n_lines` at 500.
- `mini.surround` to add/delete/replace surroundings of text objects.
- `mini.diff` supplies Git diff signs (instead of `gitsigns.nvim`); Snacks' statuscolumn recognizes `MiniDiffSign`.

### 5.6 Formatting

`conform.nvim` formats on save with a **1s** timeout, falling back to the LSP.

| Filetypes                     | Formatters  |
| ----------------------------- | ----------- |
| astro, ts, tsx, js, jsx, json | biome       |
| markdown                      | mdformat    |
| lua                           | stylua      |
| sh, bash, zsh                 | shfmt       |
| fish                          | fish_indent |

- `:ToggleFormat` toggle format-on-save off/on for the current buffer, with a notification.
  - The command lives in `config/commands.lua`

## 6. AI and Agentic workflows

### 6.1 Copy paths for agents

| Keys         | Actions                                                                    | Notes                                   |
| ------------ | -------------------------------------------------------------------------- | --------------------------------------- |
| `<leader>yf` | Copies the current file path relative to cwd with suffix `#L<line_number>` | i.e.: `lua/hugo/config/keymaps.lua#L13` |
| `<leader>yp` | Copies the absolute file path with suffix: `#L<line_number>`               |                                         |

Both shows the copied text in a notification

### 6.2 Helper keymaps

| Keys                       | Actions                                                                                                                                             | Notes                                                                                                                                    |
| -------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| `<leader>cc` (visual only) | Copies the selection as a Markdown code block with `filename="..."` and `line=...` attributes                                                       | Use fence aliases `js`, `jsx`, `ts`, `tsx` for JavaScript/TypeScript filetypes; an empty filetype still leaves a space before attributes |
| `<leader>j`                | Open's the project definitions (`package.json`, `go.mod`, `pyproject.toml`, `Justfile`/`justfile`, ...) in a centered float. `q` or `Esc` closes it |                                                                                                                                          |

## 7. Markdown authoring

`lua/hugo/config/markdown.lua` adds authoring-only keymaps, buffer-local to the `markdown` filetype. Nothing here changes how a buffer displays: no concealment, no icons, no preview.

- Every key is a state flipper: it wraps when the text is plain and unwraps when the marker is already there (just outside the selection, or carried by it).
- Normal mode acts on the word under the cursor (`mb`, `mi`, `ms`, `mc`, `mw`) or the current line (`ml`, `mt`, `mcc`); Visual mode acts on the selection.
- Multi-line emphasis puts the markers on the first line's selection start and the last line's selection end. Wiki links stay single-line.
- Each toggle applies through a single `nvim_buf_set_lines()` call: one toggle is one undo step.
- The marker toggles (`mb`, `mi`, `ms`, `mc`, `mw`) keep the character under the cursor: insertions shift it right, removals shift it left, so pressing the same key again flips the marker in place. When the cursor's own character is removed, it lands on the last character of the content.
- `ml` and `mt` act on the line and leave the cursor where it is.
- `mcc` wraps the selected lines (or the current line) in a fenced code block and unwraps them when a fence sits above and below. On wrap, the opening fence is tagged with a language inferred from the content — a shebang, or distinctive tokens like Lua's `local`/`elseif`, Go's `:=`/`func`, Python's `def`/`elif`, Dockerfile's `FROM`/`RUN` — and stays bare when nothing is confident or two languages tie. Treesitter is deliberately not used: permissive parsers score zero errors on foreign code, so error counts cannot separate languages.
- Structure is left to mdformat on save (5.6): bullet style, ordered-list numbering, table alignment. Ordered lists are never toggled by `ml`.
- Wiki links `[[target]]` are preferred over standard `[text](path)` links.
- No heading promote/demote and no TOC keymap: marksman's "Create Table of Contents" code action covers TOCs.

### 7.1 Keys

| Keys          | Action                                                                       |
| ------------- | ---------------------------------------------------------------------------- |
| `<leader>mb`  | Toggle bold `**`                                                             |
| `<leader>mi`  | Toggle italic `*`                                                            |
| `<leader>ms`  | Toggle strikethrough `~~`                                                    |
| `<leader>mc`  | Toggle inline code `` ` ``                                                   |
| `<leader>mcc` | Toggle fenced code block; tags the language when confident                   |
| `<leader>ml`  | Toggle list item `- ` (unordered only)                                       |
| `<leader>mt`  | Toggle checkbox `- [ ]` / `- [x]`; a plain `- ` item gains an empty checkbox |
| `<leader>mw`  | Toggle wiki link `[[target]]`                                                |
