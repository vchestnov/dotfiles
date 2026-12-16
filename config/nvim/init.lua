--[[

=====================================================================
==================== READ THIS BEFORE CONTINUING ====================
=====================================================================
========                                    .-----.          ========
========         .----------------------.   | === |          ========
========         |.-""""""""""""""""""-.|   |-----|          ========
========         ||                    ||   | === |          ========
========         ||   KICKSTART.NVIM   ||   |-----|          ========
========         ||                    ||   | === |          ========
========         ||                    ||   |-----|          ========
========         ||:Tutor              ||   |:::::|          ========
========         |'-..................-'|   |____o|          ========
========         `"")----------------(""`   ___________      ========
========        /::::::::::|  |::::::::::\  \ no mouse \     ========
========       /:::========|  |==hjkl==:::\  \ required \    ========
========      '""""""""""""'  '""""""""""""'  '""""""""""'   ========
========                                                     ========
=====================================================================
=====================================================================

What is Kickstart?

  Kickstart.nvim is *not* a distribution.

  Kickstart.nvim is a starting point for your own configuration.
    The goal is that you can read every line of code, top-to-bottom, understand
    what your configuration is doing, and modify it to suit your needs.

    Once you've done that, you can start exploring, configuring and tinkering to
    make Neovim your own! That might mean leaving Kickstart just the way it is for a while
    or immediately breaking it into modular pieces. It's up to you!

    If you don't know anything about Lua, I recommend taking some time to read through
    a guide. One possible example which will only take 10-15 minutes:
      - https://learnxinyminutes.com/docs/lua/

    After understanding a bit more about Lua, you can use `:help lua-guide` as a
    reference for how Neovim integrates Lua.
    - :help lua-guide
    - (or HTML version): https://neovim.io/doc/user/lua-guide.html

Kickstart Guide:

  TODO: The very first thing you should do is to run the command `:Tutor` in Neovim.

    If you don't know what this means, type the following:
      - <escape key>
      - :
      - Tutor
      - <enter key>

    (If you already know the Neovim basics, you can skip this step.)

  Once you've completed that, you can continue working through **AND READING** the rest
  of the kickstart init.lua.

  Next, run AND READ `:help`.
    This will open up a help window with some basic information
    about reading, navigating and searching the builtin help documentation.

    This should be the first place you go to look when you're stuck or confused
    with something. It's one of my favorite Neovim features.

    MOST IMPORTANTLY, we provide a keymap "<space>sh" to [s]earch the [h]elp documentation,
    which is very useful when you're not exactly sure of what you're looking for.

  I have left several `:help X` comments throughout the init.lua
    These are hints about where to find more information about the relevant settings,
    plugins or Neovim features used in Kickstart.

   NOTE: Look for lines like this

    Throughout the file. These are for you, the reader, to help you understand what is happening.
    Feel free to delete them once you know what you're doing, but they should serve as a guide
    for when you are first encountering a few different constructs in your Neovim config.

If you experience any errors while trying to install kickstart, run `:checkhealth` for more info.

I hope you enjoy your Neovim journey,
- TJ

P.S. You can delete this when you're done too. It's your config now! :)
--]]

-- Set <space> as the leader key
-- See `:help mapleader`
--  NOTE: Must happen before plugins are loaded (otherwise wrong leader will be used)
vim.g.mapleader = ' '
vim.g.maplocalleader = ' '

-- Use v:false before startup for a terminal without Nerd Font glyphs.
if vim.g.have_nerd_font == nil then
  vim.g.have_nerd_font = true
end

local config_file = vim.uv.fs_realpath(debug.getinfo(1, 'S').source:sub(2))
local shared_vim = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(config_file))) .. '/vim'
vim.opt.runtimepath:prepend(shared_vim)
vim.opt.runtimepath:append(shared_vim .. '/after')
for _, name in ipairs { 'clipboard', 'editing', 'buffers', 'completion/cmdline', 'wolfram' } do
  vim.cmd.source(shared_vim .. '/config/' .. name .. '.vim')
end

vim.g.DiffUnit = vim.g.DiffUnit or 'Char'
vim.g.DiffColors = vim.g.DiffColors or 0
vim.g.python_indent = vim.tbl_extend('force', vim.g.python_indent or {}, {
  open_paren = 'shiftwidth()',
  closed_paren_align_last_line = false,
})

-- [[ Setting options ]]
-- See `:help vim.o`
-- NOTE: You can change these options as you wish!
--  For more options, you can see `:help option-list`

-- Make line numbers default
vim.o.number = true
-- You can also add relative line numbers, to help with jumping.
--  Experiment for yourself to see if you like it!
vim.o.relativenumber = true
vim.o.wrap = false
vim.o.textwidth = 79
vim.o.copyindent = true
vim.o.showmatch = true
vim.opt.formatoptions:append { 'c', 't' }
vim.o.completeopt = 'menuone,noselect'

-- Enable mouse mode, can be useful for resizing splits for example!
vim.o.mouse = 'a'

-- Don't show the mode, since it's already in the status line
vim.o.showmode = false

-- Sync clipboard between OS and Neovim.
--  Schedule the setting after `UiEnter` because it can increase startup-time.
--  Remove this option if you want your OS clipboard to remain independent.
--  See `:help 'clipboard'`
vim.schedule(function() vim.o.clipboard = 'unnamedplus' end)

-- Enable break indent
vim.o.breakindent = true

-- Use 4-space indentation by default
vim.o.expandtab = true
vim.o.shiftwidth = 4
vim.o.tabstop = 4
vim.o.softtabstop = 4

-- Enable undo/redo changes even after closing and reopening a file
vim.o.undofile = true

-- Case-insensitive searching UNLESS \C or one or more capital letters in the search term
vim.o.ignorecase = true
vim.o.smartcase = true

-- Keep signcolumn on by default
vim.o.signcolumn = 'yes'

-- Decrease update time
vim.o.updatetime = 250

-- Decrease mapped sequence wait time
vim.o.timeoutlen = 300

-- Configure how new splits should be opened
vim.o.splitright = true
vim.o.splitbelow = true

-- Sets how neovim will display certain whitespace characters in the editor.
--  See `:help 'list'`
--  and `:help 'listchars'`
--
--  Notice listchars is set using `vim.opt` instead of `vim.o`.
--  It is very similar to `vim.o` but offers an interface for conveniently interacting with tables.
--   See `:help lua-options`
--   and `:help lua-guide-options`
vim.o.list = true
vim.opt.listchars = { tab = '> ', trail = '.', nbsp = '_' }

-- Preview substitutions live, as you type!
vim.o.inccommand = 'split'

-- Show which line your cursor is on
vim.o.cursorline = true

-- Minimal number of screen lines to keep above and below the cursor.
vim.o.scrolloff = 3

-- Compute folds, but keep them open by default until explicitly closed.
vim.o.foldlevel = 99
vim.o.foldlevelstart = 99
vim.o.foldenable = true

-- if performing an operation that would fail due to unsaved changes in the buffer (like `:q`),
-- instead raise a dialog asking if you wish to save the current file(s)
-- See `:help 'confirm'`
vim.o.confirm = true

-- [[ Basic Keymaps ]]
--  See `:help vim.keymap.set()`

-- Clear highlights on search when pressing <Esc> in normal mode
--  See `:help hlsearch`
vim.keymap.set('n', '<Esc>', '<cmd>nohlsearch<CR>')

-- Diagnostic Config & Keymaps
-- See :help vim.diagnostic.Opts
vim.diagnostic.config {
  update_in_insert = false,
  severity_sort = true,
  float = { border = 'rounded', source = 'if_many' },
  underline = { severity = { min = vim.diagnostic.severity.WARN } },

  -- Can switch between these as you prefer
  virtual_text = true, -- Text shows up at the end of the line
  virtual_lines = false, -- Text shows up underneath the line, with virtual lines

  -- Auto open the float, so you can easily read the errors when jumping with `[d` and `]d`
  jump = { float = true },
}

vim.keymap.set('n', '<leader>q', vim.diagnostic.setloclist, { desc = 'Open diagnostic [Q]uickfix list' })

-- Exit terminal mode in the builtin terminal with a shortcut that is a bit easier
-- for people to discover. Otherwise, you normally need to press <C-\><C-n>, which
-- is not what someone will guess without a bit more experience.
--
-- NOTE: This won't work in all terminal emulators/tmux/etc. Try your own mapping
-- or just use <C-\><C-n> to exit terminal mode
vim.keymap.set('t', '<Esc><Esc>', '<C-\\><C-n>', { desc = 'Exit terminal mode' })

-- TIP: Disable arrow keys in normal mode
-- vim.keymap.set('n', '<left>', '<cmd>echo "Use h to move!!"<CR>')
-- vim.keymap.set('n', '<right>', '<cmd>echo "Use l to move!!"<CR>')
-- vim.keymap.set('n', '<up>', '<cmd>echo "Use k to move!!"<CR>')
-- vim.keymap.set('n', '<down>', '<cmd>echo "Use j to move!!"<CR>')

-- Keybinds to make split navigation easier.
--  Use CTRL+<hjkl> to switch between windows
--
--  See `:help wincmd` for a list of all window commands
vim.keymap.set('n', '<C-h>', '<C-w><C-h>', { desc = 'Move focus to the left window' })
vim.keymap.set('n', '<C-l>', '<C-w><C-l>', { desc = 'Move focus to the right window' })
vim.keymap.set('n', '<C-j>', '<C-w><C-j>', { desc = 'Move focus to the lower window' })
vim.keymap.set('n', '<C-k>', '<C-w><C-k>', { desc = 'Move focus to the upper window' })
vim.keymap.set('t', '<C-h>', '<C-\\><C-n><C-w>h', { desc = 'Move focus to the left window' })
vim.keymap.set('t', '<C-l>', '<C-\\><C-n><C-w>l', { desc = 'Move focus to the right window' })
vim.keymap.set('t', '<C-j>', '<C-\\><C-n><C-w>j', { desc = 'Move focus to the lower window' })
vim.keymap.set('t', '<C-k>', '<C-\\><C-n><C-w>k', { desc = 'Move focus to the upper window' })
vim.keymap.set('t', '<C-w>h', '<C-\\><C-n><C-w>h', { desc = 'Move focus to the left window' })
vim.keymap.set('t', '<C-w>l', '<C-\\><C-n><C-w>l', { desc = 'Move focus to the right window' })
vim.keymap.set('t', '<C-w>j', '<C-\\><C-n><C-w>j', { desc = 'Move focus to the lower window' })
vim.keymap.set('t', '<C-w>k', '<C-\\><C-n><C-w>k', { desc = 'Move focus to the upper window' })

-- NOTE: Some terminals have colliding keymaps or are not able to send distinct keycodes
-- vim.keymap.set("n", "<C-S-h>", "<C-w>H", { desc = "Move window to the left" })
-- vim.keymap.set("n", "<C-S-l>", "<C-w>L", { desc = "Move window to the right" })
-- vim.keymap.set("n", "<C-S-j>", "<C-w>J", { desc = "Move window to the lower" })
-- vim.keymap.set("n", "<C-S-k>", "<C-w>K", { desc = "Move window to the upper" })

-- [[ Basic Autocommands ]]
--  See `:help lua-guide-autocommands`

-- Highlight when yanking (copying) text
--  Try it with `yap` in normal mode
--  See `:help vim.hl.on_yank()`
vim.api.nvim_create_autocmd('TextYankPost', {
  desc = 'Highlight when yanking (copying) text',
  group = vim.api.nvim_create_augroup('kickstart-highlight-yank', { clear = true }),
  callback = function() vim.hl.on_yank() end,
})

vim.filetype.add {
  extension = {
    m = 'mma',
    wl = 'mma',
    wls = 'mma',
    wlt = 'mma',
    mt = 'mma',
    frm = 'form',
    prc = 'form',
    rr = 'asir',
    sing = 'cpp',
    tex = 'tex',
  },
}

-- [[ REPL helpers ]]

local function ensure_slime_defaults()
  vim.g.slime_target = 'neovim'
  vim.g.slime_suggest_default = 1
  vim.g.slime_menu_config = 0
  vim.g.slime_paste_file = '/tmp/.slime_paste'
  vim.g.slime_python_ipython = 1
end

local function make_repl_name(command)
  local base = 'repl://' .. command:gsub('%s+', '_')
  local candidate = base
  local suffix = 2

  while vim.fn.bufexists(candidate) == 1 do
    candidate = ('%s#%d'):format(base, suffix)
    suffix = suffix + 1
  end

  return candidate
end

local function close_terminal_windows(terminal_buf)
  for _, win in ipairs(vim.fn.win_findbuf(terminal_buf)) do
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end
end

local function set_slime_target(source_buf, terminal_buf)
  local ok, jobid = pcall(vim.api.nvim_get_option_value, 'channel', { buf = terminal_buf })
  if not ok or not jobid or jobid <= 0 then
    vim.notify('Could not detect terminal job id for vim-slime.', vim.log.levels.WARN)
    return
  end

  local ok_pid, pid = pcall(vim.fn.jobpid, jobid)
  vim.b[source_buf].slime_config = {
    jobid = jobid,
    pid = ok_pid and pid or '',
  }
  vim.b[source_buf].slime_target = 'neovim'
end

local function configure_repl_terminal_buffer(terminal_buf, command)
  vim.bo[terminal_buf].bufhidden = 'hide'
  vim.b[terminal_buf].is_user_repl = true

  local ok_name = pcall(vim.api.nvim_buf_set_name, terminal_buf, make_repl_name(command))
  if not ok_name then
    vim.notify('Could not rename REPL terminal buffer.', vim.log.levels.WARN)
  end

  vim.api.nvim_create_autocmd('BufEnter', {
    buffer = terminal_buf,
    callback = function()
      if vim.bo[terminal_buf].buftype == 'terminal' then
        vim.cmd('startinsert')
      end
    end,
  })

  vim.api.nvim_create_autocmd('TermClose', {
    buffer = terminal_buf,
    once = true,
    callback = function()
      vim.schedule(function()
        close_terminal_windows(terminal_buf)
      end)
    end,
  })
end

local function configure_repl_terminal_window(terminal_window)
  vim.wo[terminal_window].number = false
  vim.wo[terminal_window].relativenumber = false
  vim.wo[terminal_window].signcolumn = 'no'
  vim.wo[terminal_window].foldcolumn = '0'
  vim.wo[terminal_window].statuscolumn = ''
  vim.wo[terminal_window].cursorline = false
end

local function open_repl(layout, command)
  local size = tonumber(command:match('^(%d+)%s'))
  if size and size > 0 then command = command:gsub('^%d+%s+', '', 1) end
  if command == '' then
    vim.notify('Usage: :ReplV [size] {command} or :ReplH [size] {command}', vim.log.levels.ERROR)
    return
  end

  local source_buf = vim.api.nvim_get_current_buf()

  if layout == 'vertical' then
    size = size or 120
    vim.cmd(('vertical botright %dsplit'):format(size))
  else
    size = size or 25
    vim.cmd(('botright %dsplit'):format(size))
  end

  vim.cmd('enew')
  local terminal_buf = vim.api.nvim_get_current_buf()
  vim.fn.jobstart(command, { term = true })

  local terminal_window = vim.api.nvim_get_current_win()
  configure_repl_terminal_buffer(terminal_buf, command)
  configure_repl_terminal_window(terminal_window)

  if layout == 'vertical' then
    vim.cmd(('vertical resize %d'):format(size))
    vim.wo.winfixwidth = true
  else
    vim.cmd(('resize %d'):format(size))
    vim.wo.winfixheight = true
  end

  set_slime_target(source_buf, terminal_buf)
  vim.cmd('wincmd p')
end

ensure_slime_defaults()
vim.cmd.source(shared_vim .. '/config/slime-escape.vim')

for name, layout in pairs { Repl = 'vertical', ReplV = 'vertical', ReplH = 'horizontal' } do
  vim.api.nvim_create_user_command(name, function(opts) open_repl(layout, opts.args) end, {
    nargs = '*',
    complete = function(lead, line, cursor)
      local args = line:sub(1, cursor):gsub('^%s*%S+%s+', '')
      if args:match('^%d+$') then return {} end
      args = args:gsub('^%d+%s+', '')
      return vim.tbl_map(vim.fn.fnameescape, vim.fn.getcompletion('!' .. args, 'cmdline', true))
    end,
  })
end

-- [[ Install `lazy.nvim` plugin manager ]]
--    See `:help lazy.nvim.txt` or https://github.com/folke/lazy.nvim for more info
local lazypath = vim.fn.stdpath 'data' .. '/lazy/lazy.nvim'
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local lazyrepo = 'https://github.com/folke/lazy.nvim.git'
  local out = vim.fn.system { 'git', 'clone', '--filter=blob:none', '--branch=stable', lazyrepo, lazypath }
  if vim.v.shell_error ~= 0 then error('Error cloning lazy.nvim:\n' .. out) end
end

---@type vim.Option
local rtp = vim.opt.rtp
rtp:prepend(lazypath)

-- Keep plugin-manager writes out of the symlinked, tracked configuration.
-- The committed lockfile seeds the first installation.
local lazy_lockfile = vim.fn.stdpath 'state' .. '/lazy-lock.json'
if not vim.uv.fs_stat(lazy_lockfile) then
  local tracked_lockfile = vim.fn.stdpath 'config' .. '/lazy-lock.json'
  vim.fn.mkdir(vim.fn.stdpath 'state', 'p')
  if vim.uv.fs_stat(tracked_lockfile) then vim.fn.writefile(vim.fn.readfile(tracked_lockfile), lazy_lockfile) end
end

-- [[ Configure and install plugins ]]
--
--  To check the current status of your plugins, run
--    :Lazy
--
--  You can press `?` in this menu for help. Use `:q` to close the window
--
--  To update plugins you can run
--    :Lazy update
--
-- NOTE: Here is where you install your plugins.
require('lazy').setup({
  -- NOTE: Plugins can be added via a link or github org/name. To run setup automatically, use `opts = {}`
  { 'NMAC427/guess-indent.nvim', opts = { filetype_exclude = { 'netrw', 'tutor', 'mma' } } },

  {
    'jpalardy/vim-slime',
    lazy = false,
    init = ensure_slime_defaults,
    config = function()
      vim.keymap.set('n', '<F1>', '<Plug>SlimeParagraphSend', {
        remap = true,
        silent = true,
        desc = 'Send paragraph to REPL',
      })
      vim.keymap.set('x', '<F1>', '<Plug>SlimeRegionSend', {
        remap = true,
        silent = true,
        desc = 'Send selection to REPL',
      })
    end,
  },

  -- Alternatively, use `config = function() ... end` for full control over the configuration.
  -- If you prefer to call `setup` explicitly, use:
  --    {
  --        'lewis6991/gitsigns.nvim',
  --        config = function()
  --            require('gitsigns').setup({
  --                -- Your gitsigns configuration here
  --            })
  --        end,
  --    }
  --
  -- Here is a more advanced example where we pass configuration
  -- options to `gitsigns.nvim`.
  --
  -- See `:help gitsigns` to understand what the configuration keys do
  { -- Adds git related signs to the gutter, as well as utilities for managing changes
    'lewis6991/gitsigns.nvim',
    ---@module 'gitsigns'
    ---@type Gitsigns.Config
    ---@diagnostic disable-next-line: missing-fields
    opts = {
      signs = {
        add = { text = '+' }, ---@diagnostic disable-line: missing-fields
        change = { text = '~' }, ---@diagnostic disable-line: missing-fields
        delete = { text = '_' }, ---@diagnostic disable-line: missing-fields
        topdelete = { text = '^' }, ---@diagnostic disable-line: missing-fields
        changedelete = { text = '~' }, ---@diagnostic disable-line: missing-fields
      },
      on_attach = function(buf)
        local gs = require 'gitsigns'
        local function map(mode, key, action, desc)
          vim.keymap.set(mode, key, action, { buffer = buf, desc = desc })
        end
        for key, direction in pairs { [']c'] = 'next', ['[c'] = 'prev' } do
          map('n', key, function()
            if vim.wo.diff then vim.cmd.normal { key, bang = true } else gs.nav_hunk(direction) end
          end, 'Git ' .. direction .. ' hunk')
        end
        map('n', '<leader>hp', gs.preview_hunk, 'Git preview hunk')
        map('n', '<leader>hb', gs.blame_line, 'Git blame line')
        map('n', '<leader>hs', gs.stage_hunk, 'Git stage hunk')
        map('x', '<leader>hs', function() gs.stage_hunk { vim.fn.line '.', vim.fn.line 'v' } end, 'Git stage selection')
        map({ 'o', 'x' }, 'ih', gs.select_hunk, 'Git hunk')
      end,
    },
  },

  {
    'tpope/vim-fugitive',
  },

  {
    'nvim-neo-tree/neo-tree.nvim',
    branch = 'v3.x',
    commit = '1a14083046d96e88e361d1da00761c40d45012f3',
    dependencies = { 'nvim-lua/plenary.nvim', { 'MunifTanjim/nui.nvim', commit = '10fc361835c856ba4233ef5ea135b919bf3dce97' } },
    cmd = 'Neotree',
    keys = { { '\\', '<Cmd>Neotree reveal<CR>', desc = 'Reveal file in tree' } },
    opts = {
      close_if_last_window = true,
      filesystem = { window = { mappings = { ['\\'] = 'close_window' } } },
      default_component_configs = not vim.g.have_nerd_font and {
        indent = { indent_marker = '|', last_indent_marker = '`', expander_collapsed = '>', expander_expanded = 'v' },
        icon = {
          folder_closed = '+',
          folder_open = '-',
          folder_empty = '+',
          folder_empty_open = '-',
          default = ' ',
          selected = '[x]',
          provider = function(icon) return icon end,
        },
        diagnostics = { symbols = { error = 'E', warn = 'W', info = 'I', hint = 'H' } },
        git_status = {
          symbols = {
            added = '+',
            deleted = 'D',
            modified = 'M',
            renamed = 'R',
            untracked = '?',
            ignored = 'I',
            unstaged = '~',
            staged = 'S',
            conflict = '!',
          },
        },
      } or nil,
    },
  },

  -- NOTE: Plugins can also be configured to run Lua code when they are loaded.
  --
  -- This is often very useful to both group configuration, as well as handle
  -- lazy loading plugins that don't need to be loaded immediately at startup.
  --
  -- For example, in the following configuration, we use:
  --  event = 'VimEnter'
  --
  -- which loads which-key before all the UI elements are loaded. Events can be
  -- normal autocommands events (`:help autocmd-events`).
  --
  -- Then, because we use the `opts` key (recommended), the configuration runs
  -- after the plugin has been loaded as `require(MODULE).setup(opts)`.

  { -- Useful plugin to show you pending keybinds.
    'folke/which-key.nvim',
    event = 'VimEnter',
    ---@module 'which-key'
    ---@type wk.Opts
    ---@diagnostic disable-next-line: missing-fields
    opts = {
      -- Give quick key sequences 500 ms before opening the hint panel.
      delay = 500,
      icons = {
        mappings = vim.g.have_nerd_font,
        keys = {
          Up = 'Up ',
          Down = 'Down ',
          Left = 'Left ',
          Right = 'Right ',
          C = 'Ctrl+',
          M = 'Alt+',
          D = 'Super+',
          S = 'Shift+',
          CR = 'Enter',
          Esc = 'Esc',
          ScrollWheelDown = 'WheelDown',
          ScrollWheelUp = 'WheelUp',
          NL = 'Enter',
          BS = 'Backspace',
          Space = 'Space',
          Tab = 'Tab',
          F1 = 'F1',
          F2 = 'F2',
          F3 = 'F3',
          F4 = 'F4',
          F5 = 'F5',
          F6 = 'F6',
          F7 = 'F7',
          F8 = 'F8',
          F9 = 'F9',
          F10 = 'F10',
          F11 = 'F11',
          F12 = 'F12',
        },
      },

      -- Document existing key chains
      spec = {
        { '<leader>s', group = '[S]earch', mode = { 'n', 'v' } },
        { '<leader>t', group = '[T]oggle' },
        { '<leader>h', group = 'Git [H]unk', mode = { 'n', 'v' } }, -- Enable gitsigns recommended keymaps first
        { 'gr', group = 'LSP Actions', mode = { 'n' } },
        { '<leader>b', group = 'Buffers' },
        { '<leader>w', group = 'Wolfram' },
      },
    },
    keys = { { '<leader>?', '<Cmd>WhichKey<CR>', desc = 'Show keymaps' } },
  },

  -- NOTE: Plugins can specify dependencies.
  --
  -- The dependencies are proper plugin specifications as well - anything
  -- you do for a plugin at the top level, you can do for a dependency.
  --
  -- Use the `dependencies` key to specify the dependencies of a particular plugin

  { -- Fuzzy Finder (files, lsp, etc)
    'nvim-telescope/telescope.nvim',
    -- By default, Telescope is included and acts as your picker for everything.

    -- If you would like to switch to a different picker (like snacks, or fzf-lua)
    -- you can disable the Telescope plugin by setting enabled to false and enable
    -- your replacement picker by requiring it explicitly (e.g. 'custom.plugins.snacks')

    -- Note: If you customize your config for yourself,
    -- it’s best to remove the Telescope plugin config entirely
    -- instead of just disabling it here, to keep your config clean.
    enabled = true,
    event = 'VimEnter',
    cmd = { 'Telescope', 'BDelete', 'RGW' },
    dependencies = {
      'nvim-lua/plenary.nvim',
      { -- If encountering errors, see telescope-fzf-native README for installation instructions
        'nvim-telescope/telescope-fzf-native.nvim',

        -- `build` is used to run some command when the plugin is installed/updated.
        -- This is only run then, not every time Neovim starts up.
        build = 'make',

        -- `cond` is a condition used to determine whether this plugin should be
        -- installed and loaded.
        cond = function() return vim.fn.executable 'make' == 1 end,
      },
      { 'nvim-telescope/telescope-ui-select.nvim' },
    },
    config = function()
      local actions = require 'telescope.actions'

      -- Telescope is a fuzzy finder that comes with a lot of different things that
      -- it can fuzzy find! It's more than just a "file finder", it can search
      -- many different aspects of Neovim, your workspace, LSP, and more!
      --
      -- The easiest way to use Telescope, is to start by doing something like:
      --  :Telescope help_tags
      --
      -- After running this command, a window will open up and you're able to
      -- type in the prompt window. You'll see a list of `help_tags` options and
      -- a corresponding preview of the help.
      --
      -- Two important keymaps to use while in Telescope are:
      --  - Insert mode: <c-/>
      --  - Normal mode: ?
      --
      -- This opens a window that shows you all of the keymaps for the current
      -- Telescope picker. This is really useful to discover what Telescope can
      -- do as well as how to actually do it!

      -- [[ Configure Telescope ]]
      -- See `:help telescope` and `:help telescope.setup()`
      require('telescope').setup {
        defaults = {
          mappings = {
            i = {
              ['<C-j>'] = actions.move_selection_next,
              ['<C-k>'] = actions.move_selection_previous,
            },
            n = {
              ['<C-j>'] = actions.move_selection_next,
              ['<C-k>'] = actions.move_selection_previous,
            },
          },
        },
        extensions = {
          ['ui-select'] = { require('telescope.themes').get_dropdown() },
        },
      }

      -- Enable Telescope extensions if they are installed
      pcall(require('telescope').load_extension, 'fzf')
      pcall(require('telescope').load_extension, 'ui-select')

      -- See `:help telescope.builtin`
      local builtin = require 'telescope.builtin'
      local pickers = require 'dotfiles.pickers'
      vim.api.nvim_create_user_command('BDelete', pickers.delete_buffers, {})
      vim.api.nvim_create_user_command('RGW', pickers.project_words, {})
      vim.keymap.set('n', '<leader>bb', builtin.buffers, { desc = 'Find existing buffers' })
      vim.keymap.set('n', '<leader>bd', pickers.delete_buffers, { desc = 'Delete selected buffers' })
      vim.keymap.set({ 'n', 'x' }, '<leader>rg', pickers.grep_word, { desc = 'Live grep from selection' })
      vim.keymap.set('n', '<leader>sh', builtin.help_tags, { desc = '[S]earch [H]elp' })
      vim.keymap.set('n', '<leader>sk', builtin.keymaps, { desc = '[S]earch [K]eymaps' })
      vim.keymap.set('n', '<leader>sf', builtin.find_files, { desc = '[S]earch [F]iles' })
      vim.keymap.set('n', '<leader>ss', builtin.builtin, { desc = '[S]earch [S]elect Telescope' })
      vim.keymap.set({ 'n', 'v' }, '<leader>sw', builtin.grep_string, { desc = '[S]earch current [W]ord' })
      vim.keymap.set('n', '<leader>sg', builtin.live_grep, { desc = '[S]earch by [G]rep' })
      vim.keymap.set('n', '<leader>sd', builtin.diagnostics, { desc = '[S]earch [D]iagnostics' })
      vim.keymap.set('n', '<leader>sr', builtin.resume, { desc = '[S]earch [R]esume' })
      vim.keymap.set('n', '<leader>s.', builtin.oldfiles, { desc = '[S]earch Recent Files ("." for repeat)' })
      vim.keymap.set('n', '<leader>sc', builtin.commands, { desc = '[S]earch [C]ommands' })
      vim.keymap.set('n', '<leader><leader>', builtin.buffers, { desc = '[ ] Find existing buffers' })

      -- This runs on LSP attach per buffer (see main LSP attach function in 'neovim/nvim-lspconfig' config for more info,
      -- it is better explained there). This allows easily switching between pickers if you prefer using something else!
      vim.api.nvim_create_autocmd('LspAttach', {
        group = vim.api.nvim_create_augroup('telescope-lsp-attach', { clear = true }),
        callback = function(event)
          local buf = event.buf

          -- Find references for the word under your cursor.
          vim.keymap.set('n', 'grr', builtin.lsp_references, { buffer = buf, desc = '[G]oto [R]eferences' })

          -- Jump to the implementation of the word under your cursor.
          -- Useful when your language has ways of declaring types without an actual implementation.
          vim.keymap.set('n', 'gri', builtin.lsp_implementations, { buffer = buf, desc = '[G]oto [I]mplementation' })

          -- Jump to the definition of the word under your cursor.
          -- This is where a variable was first declared, or where a function is defined, etc.
          -- To jump back, press <C-t>.
          vim.keymap.set('n', 'grd', builtin.lsp_definitions, { buffer = buf, desc = '[G]oto [D]efinition' })

          -- Fuzzy find all the symbols in your current document.
          -- Symbols are things like variables, functions, types, etc.
          vim.keymap.set('n', 'gO', builtin.lsp_document_symbols, { buffer = buf, desc = 'Open Document Symbols' })

          -- Fuzzy find all the symbols in your current workspace.
          -- Similar to document symbols, except searches over your entire project.
          vim.keymap.set('n', 'gW', builtin.lsp_dynamic_workspace_symbols, { buffer = buf, desc = 'Open Workspace Symbols' })

          -- Jump to the type of the word under your cursor.
          -- Useful when you're not sure what type a variable is and you want to see
          -- the definition of its *type*, not where it was *defined*.
          vim.keymap.set('n', 'grt', builtin.lsp_type_definitions, { buffer = buf, desc = '[G]oto [T]ype Definition' })
        end,
      })

      -- Override default behavior and theme when searching
      vim.keymap.set('n', '<leader>/', function()
        -- You can pass additional configuration to Telescope to change the theme, layout, etc.
        builtin.current_buffer_fuzzy_find(require('telescope.themes').get_dropdown {
          winblend = 10,
          previewer = false,
        })
      end, { desc = '[/] Fuzzily search in current buffer' })

      -- It's also possible to pass additional configuration options.
      --  See `:help telescope.builtin.live_grep()` for information about particular keys
      vim.keymap.set(
        'n',
        '<leader>s/',
        function()
          builtin.live_grep {
            grep_open_files = true,
            prompt_title = 'Live Grep in Open Files',
          }
        end,
        { desc = '[S]earch [/] in Open Files' }
      )

      -- Shortcut for searching your Neovim configuration files
      vim.keymap.set('n', '<leader>sn', function() builtin.find_files { cwd = vim.fn.stdpath 'config' } end, { desc = '[S]earch [N]eovim files' })
    end,
  },

  -- LSP Plugins
  {
    -- Main LSP Configuration
    'neovim/nvim-lspconfig',
    dependencies = {
      -- Automatically install LSPs and related tools to stdpath for Neovim
      -- Mason must be loaded before its dependents so we need to set it up here.
      {
        'mason-org/mason.nvim',
        ---@module 'mason.settings'
        ---@type MasonSettings
        ---@diagnostic disable-next-line: missing-fields
        opts = { PATH = 'append' },
      },
      'WhoIsSethDaniel/mason-tool-installer.nvim',

      -- Useful status updates for LSP.
      { 'j-hui/fidget.nvim', opts = {} },
    },
    config = function()
      -- Brief aside: **What is LSP?**
      --
      -- LSP is an initialism you've probably heard, but might not understand what it is.
      --
      -- LSP stands for Language Server Protocol. It's a protocol that helps editors
      -- and language tooling communicate in a standardized fashion.
      --
      -- In general, you have a "server" which is some tool built to understand a particular
      -- language (such as `gopls`, `lua_ls`, `rust_analyzer`, etc.). These Language Servers
      -- (sometimes called LSP servers, but that's kind of like ATM Machine) are standalone
      -- processes that communicate with some "client" - in this case, Neovim!
      --
      -- LSP provides Neovim with features like:
      --  - Go to definition
      --  - Find references
      --  - Autocompletion
      --  - Symbol Search
      --  - and more!
      --
      -- Thus, Language Servers are external tools that must be installed separately from
      -- Neovim. This is where `mason` and related plugins come into play.
      --
      -- If you're wondering about lsp vs treesitter, you can check out the wonderfully
      -- and elegantly composed help section, `:help lsp-vs-treesitter`

      --  This function gets run when an LSP attaches to a particular buffer.
      --    That is to say, every time a new file is opened that is associated with
      --    an lsp (for example, opening `main.rs` is associated with `rust_analyzer`) this
      --    function will be executed to configure the current buffer
      vim.api.nvim_create_autocmd('LspAttach', {
        group = vim.api.nvim_create_augroup('kickstart-lsp-attach', { clear = true }),
        callback = function(event)
          -- NOTE: Remember that Lua is a real programming language, and as such it is possible
          -- to define small helper and utility functions so you don't have to repeat yourself.
          --
          -- In this case, we create a function that lets us more easily define mappings specific
          -- for LSP related items. It sets the mode, buffer and description for us each time.
          local map = function(keys, func, desc, mode)
            mode = mode or 'n'
            vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = 'LSP: ' .. desc })
          end

          -- Rename the variable under your cursor.
          --  Most Language Servers support renaming across files, etc.
          map('grn', vim.lsp.buf.rename, '[R]e[n]ame')

          -- Execute a code action, usually your cursor needs to be on top of an error
          -- or a suggestion from your LSP for this to activate.
          map('gra', vim.lsp.buf.code_action, '[G]oto Code [A]ction', { 'n', 'x' })

          -- WARN: This is not Goto Definition, this is Goto Declaration.
          --  For example, in C this would take you to the header.
          map('grD', vim.lsp.buf.declaration, '[G]oto [D]eclaration')
          local picker = require 'telescope.builtin'
          map('gd', picker.lsp_definitions, 'Definitions')
          map('gD', vim.lsp.buf.declaration, 'Declaration')
          map('gi', picker.lsp_implementations, 'Implementations')
          map('gr', picker.lsp_references, 'References')
          map('<leader>rn', vim.lsp.buf.rename, 'Rename')
          map('<leader>ca', vim.lsp.buf.code_action, 'Code action', { 'n', 'x' })
          map('<leader>ds', picker.lsp_document_symbols, 'Document symbols')
          map('<leader>ws', picker.lsp_dynamic_workspace_symbols, 'Workspace symbols')

          -- The following two autocommands are used to highlight references of the
          -- word under your cursor when your cursor rests there for a little while.
          --    See `:help CursorHold` for information about when this is executed
          --
          -- When you move your cursor, the highlights will be cleared (the second autocommand).
          local client = vim.lsp.get_client_by_id(event.data.client_id)
          if vim.g.dotfiles_lsp_document_highlight == 1 and client and client:supports_method('textDocument/documentHighlight', event.buf) then
            local highlight_augroup = vim.api.nvim_create_augroup('kickstart-lsp-highlight', { clear = false })
            vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
              buffer = event.buf,
              group = highlight_augroup,
              callback = vim.lsp.buf.document_highlight,
            })

            vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI' }, {
              buffer = event.buf,
              group = highlight_augroup,
              callback = vim.lsp.buf.clear_references,
            })

            vim.api.nvim_create_autocmd('LspDetach', {
              group = vim.api.nvim_create_augroup('kickstart-lsp-detach', { clear = true }),
              callback = function(event2)
                vim.lsp.buf.clear_references()
                vim.api.nvim_clear_autocmds { group = 'kickstart-lsp-highlight', buffer = event2.buf }
              end,
            })
          end

          -- The following code creates a keymap to toggle inlay hints in your
          -- code, if the language server you are using supports them
          --
          -- This may be unwanted, since they displace some of your code
          if client and client:supports_method('textDocument/inlayHint', event.buf) then
            map('<leader>th', function() vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled { bufnr = event.buf }) end, '[T]oggle Inlay [H]ints')
          end
        end,
      })

      -- Enable the following language servers
      --  Feel free to add/remove any LSPs that you want here. They will automatically be installed.
      --  See `:help lsp-config` for information about keys and how to configure
      ---@type table<string, vim.lsp.Config>
      local servers = {
        clangd = {
          cmd = {
            'clangd',
            vim.g.dotfiles_clangd_background_index == 1 and '--background-index' or '--background-index=false',
            vim.g.dotfiles_clangd_tidy == 1 and '--clang-tidy' or '--clang-tidy=false',
            '--query-driver=/usr/bin/c++,/usr/bin/g++',
          },
        },
        -- gopls = {},
        pylsp = {},
        -- rust_analyzer = {},
        --
        -- Some languages (like typescript) have entire language plugins that can be useful:
        --    https://github.com/pmizio/typescript-tools.nvim
        --
        -- But for many setups, the LSP (`ts_ls`) will work just fine
        -- ts_ls = {},
        julials = {
          cmd = function(dispatchers, config)
            local julia_lsp = vim.fn.expand '~/.local/bin/julia-lsp'

            if vim.fn.executable(julia_lsp) ~= 1 then julia_lsp = vim.fn.exepath 'julia-lsp' end

            if julia_lsp == '' then
              local mason_julia_lsp = vim.fs.joinpath(vim.fn.stdpath 'data', 'mason', 'bin', 'julia-lsp')
              if vim.fn.executable(mason_julia_lsp) == 1 then julia_lsp = mason_julia_lsp end
            end

            local root = (config or {}).root_dir or vim.fn.getcwd()
            return vim.lsp.rpc.start({ julia_lsp, root }, dispatchers)
          end,
          root_dir = function(bufnr, on_dir)
            local root = vim.fs.root(bufnr, { { 'Project.toml', 'JuliaProject.toml' }, { '.git' } })
            local filename = vim.api.nvim_buf_get_name(bufnr)

            if not root and filename ~= '' then root = vim.fs.dirname(filename) end
            if not root or root == '' then root = vim.fn.getcwd() end

            on_dir(root)
          end,
          single_file_support = true,
        },
        wolfram_lsp = {
          cmd = function(dispatchers, config)
            local wolfram_lsp = vim.fn.expand '~/.local/bin/wolfram-lsp'

            if vim.fn.executable(wolfram_lsp) ~= 1 then wolfram_lsp = vim.fn.exepath 'wolfram-lsp' end
            if wolfram_lsp == '' then return nil end

            return vim.lsp.rpc.start({ wolfram_lsp }, dispatchers, { cwd = (config or {}).root_dir or vim.fn.getcwd() })
          end,
          filetypes = { 'mma' },
          init_options = { semanticTokens = false },
          root_dir = function(bufnr, on_dir)
            local root = vim.fs.root(bufnr, { 'PacletInfo.wl', '.git' })
            local filename = vim.api.nvim_buf_get_name(bufnr)

            if not root and filename ~= '' then root = vim.fs.dirname(filename) end
            if not root or root == '' then root = vim.fn.getcwd() end

            on_dir(root)
          end,
          single_file_support = true,
        },

        -- Special Lua Config, as recommended by neovim help docs
        lua_ls = {
          on_init = function(client)
            client.server_capabilities.documentFormattingProvider = false -- Disable formatting (formatting is done by stylua)

            if client.workspace_folders then
              local path = client.workspace_folders[1].name
              if path ~= vim.fn.stdpath 'config' and (vim.uv.fs_stat(path .. '/.luarc.json') or vim.uv.fs_stat(path .. '/.luarc.jsonc')) then return end
            end

            client.config.settings.Lua = vim.tbl_deep_extend('force', client.config.settings.Lua, {
              runtime = {
                version = 'LuaJIT',
                path = { 'lua/?.lua', 'lua/?/init.lua' },
              },
              workspace = {
                checkThirdParty = false,
                -- NOTE: this is a lot slower and will cause issues when working on your own configuration.
                --  See https://github.com/neovim/nvim-lspconfig/issues/3189
                library = vim.tbl_extend('force', vim.api.nvim_get_runtime_file('', true), {
                  '${3rd}/luv/library',
                  '${3rd}/busted/library',
                }),
              },
            })
          end,
          ---@type lspconfig.settings.lua_ls
          settings = {
            Lua = {
              format = { enable = false }, -- Disable formatting (formatting is done by stylua)
            },
          },
        },
      }

      -- Ensure the servers and tools above are installed
      --
      -- To check the current status of installed tools and/or manually install
      -- other tools, you can run
      --    :Mason
      --
      -- You can press `g?` for help in this menu.
      local tools = {
        clangd = 'clangd',
        pylsp = 'python-lsp-server',
        ['julia-lsp'] = 'julia-lsp',
        ['lua-language-server'] = 'lua-language-server',
        stylua = 'stylua',
      }
      local ensure_installed = {}
      for executable, package in pairs(tools) do
        if vim.fn.executable(executable) == 0 then table.insert(ensure_installed, package) end
      end

      require('mason-tool-installer').setup { ensure_installed = ensure_installed, run_on_start = #ensure_installed > 0 }

      for name, server in pairs(servers) do
        server.capabilities = require('blink.cmp').get_lsp_capabilities(server.capabilities)
        vim.lsp.config(name, server)
      end

      local enabled = false
      local function enable_servers(enable)
        for name in pairs(servers) do
          if not enable or name ~= 'wolfram_lsp'
            or (vim.g.dotfiles_disable_wolfram_lsp ~= 1
              and (vim.fn.executable 'wolfram-lsp' == 1 or vim.fn.executable(vim.fn.expand '~/.local/bin/wolfram-lsp') == 1))
          then
            vim.lsp.enable(name, enable)
          end
        end
        enabled = enable
      end
      vim.api.nvim_create_user_command('LspOn', function() enable_servers(true) end, {})
      for _, name in ipairs { 'LspOff', 'LspHardOff' } do
        vim.api.nvim_create_user_command(name, function() enable_servers(false) end, {})
      end
      vim.api.nvim_create_user_command('LspToggle', function() enable_servers(not enabled) end, {})
      vim.api.nvim_create_user_command('LspToggleDiagnostics', function()
        vim.diagnostic.enable(not vim.diagnostic.is_enabled())
      end, {})
      if vim.g.dotfiles_lsp_auto_enable == 1 then enable_servers(true) end
    end,
  },

  { -- Autoformat
    'stevearc/conform.nvim',
    event = { 'BufWritePre' },
    cmd = { 'ConformInfo' },
    keys = {
      {
        '<leader>f',
        function() require('conform').format { async = true } end,
        mode = '',
        desc = '[F]ormat buffer',
      },
    },
    ---@module 'conform'
    ---@type conform.setupOpts
    opts = {
      notify_on_error = false,
      format_on_save = function(bufnr)
        -- You can specify filetypes to autoformat on save here:
        local enabled_filetypes = {
          -- lua = true,
          -- python = true,
        }
        if enabled_filetypes[vim.bo[bufnr].filetype] then
          return { timeout_ms = 500 }
        else
          return nil
        end
      end,
      default_format_opts = {
        lsp_format = 'fallback', -- Use external formatters if configured below, otherwise use LSP formatting. Set to `false` to disable LSP formatting entirely.
      },
      -- You can also specify external formatters in here.
      formatters_by_ft = {
        -- rust = { 'rustfmt' },
        -- Conform can also run multiple formatters sequentially
        -- python = { "isort", "black" },
        --
        -- You can use 'stop_after_first' to run the first available formatter from the list
        -- javascript = { "prettierd", "prettier", stop_after_first = true },
      },
    },
  },

  { -- Autocompletion
    'saghen/blink.cmp',
    event = 'VimEnter',
    version = '1.*',
    dependencies = {
      -- Snippet Engine
      {
        'L3MON4D3/LuaSnip',
        version = '2.*',
        build = (function()
          -- Build Step is needed for regex support in snippets.
          -- This step is not supported in many windows environments.
          -- Remove the below condition to re-enable on windows.
          if vim.fn.has 'win32' == 1 or vim.fn.executable 'make' == 0 then return end
          return 'make install_jsregexp'
        end)(),
        dependencies = {
          -- `friendly-snippets` contains a variety of premade snippets.
          --    See the README about individual language/framework/plugin snippets:
          --    https://github.com/rafamadriz/friendly-snippets
          -- {
          --   'rafamadriz/friendly-snippets',
          --   config = function()
          --     require('luasnip.loaders.from_vscode').lazy_load()
          --   end,
          -- },
        },
        config = function()
          local ls = require 'luasnip'
          local s = ls.snippet
          local i = ls.insert_node
          local t = ls.text_node
          local fmt = require('luasnip.extras.fmt').fmt
          local rep = require('luasnip.extras').rep

          ls.setup {}

          ls.add_snippets('mma', {
            s(
              'mod',
              fmt(
                [[
                  Module[{{{}}}, 
                    {}
                  ]
                ]],
                { i(1), i(0) }
              )
            ),
            s(
              'blk',
              fmt(
                [[
                  Block[{{{}}}, 
                    {}
                  ]
                ]],
                { i(1), i(0) }
              )
            ),
            s(
              'wh',
              fmt(
                [[
                  Which[
                    {}, {},
                    True, {}
                  ]
                ]],
                { i(1, 'condition'), i(2, 'value'), i(0) }
              )
            ),
            s('usage', fmt([[{}::usage = "{}";]], { i(1, 'symbol'), i(0, 'description') })),
            s(
              'rcomp',
              fmt(
                [[
                  RightComposition[
                    {},
                    Identity
                  ]
                ]],
                { i(0) }
              )
            ),
          })

          local tex_snippets = {
            s(
              'beg',
              fmt(
                [[
                  \begin{{{}}}
                    {}
                  \end{{{}}}
                ]],
                { i(1, 'env'), i(0), rep(1) }
              )
            ),
            s(
              'ali',
              fmt(
                [[
                  \begin{{align}}
                    {}
                  \end{{align}}
                ]],
                { i(0) }
              )
            ),
            s(
              'fig',
              fmt(
                [[
                  \begin{{figure}}[{}]
                    \centering
                    \includegraphics[width={}\textwidth]{{{}}}
                    \caption{{{}}}
                    \label{{fig:{}}}
                  \end{{figure}}
                ]],
                { i(1, 'tbp'), i(2, '0.8'), i(3, 'file'), i(4, 'caption'), i(5, 'label') }
              )
            ),
            s(
              'thm',
              fmt(
                [[
                  \begin{{theorem}}[{}]
                    {}
                  \end{{theorem}}
                ]],
                { i(1, 'name'), i(0) }
              )
            ),
          }

          ls.add_snippets('tex', tex_snippets)
          ls.add_snippets('plaintex', tex_snippets)
        end,
      },
    },
    ---@module 'blink.cmp'
    ---@type blink.cmp.Config
    opts = {
      keymap = require('dotfiles.completion').keymap,
      appearance = { nerd_font_variant = 'mono' },
      completion = {
        trigger = { show_on_keyword = false, show_on_trigger_character = false },
        list = { selection = { preselect = false, auto_insert = false } },
        menu = { draw = { columns = { { 'label', 'label_description', gap = 1 }, { 'kind' } } } },
        documentation = { auto_show = false },
      },
      cmdline = { enabled = false },
      sources = {
        default = { 'lsp', 'path', 'snippets', 'buffer' },
        per_filetype = {
          mma = function()
            local sources = { 'lsp', 'path', 'snippets', 'buffer' }
            if vim.g.dotfiles_wolfram_completion_enabled ~= 0 then
              table.insert(sources, 1, 'wolfram')
            end
            return sources
          end,
        },
        providers = {
          lsp = { fallbacks = {} },
          path = { fallbacks = {} },
          wolfram = { name = 'Wolfram', module = 'dotfiles.completion' },
        },
      },
      snippets = { preset = 'luasnip' },
      fuzzy = { implementation = 'lua', sorts = { require('dotfiles.completion').rank, 'score', 'sort_text' } },
      -- Shows a signature help window while you type arguments for a function
      signature = { enabled = true },
    },
  },

  { -- You can easily change to a different colorscheme.
    -- Change the name of the colorscheme plugin below, and then
    -- change the command in the config to whatever the name of that colorscheme is.
    --
    -- If you want to see what colorschemes are already installed, you can use `:Telescope colorscheme`.
    'folke/tokyonight.nvim',
    priority = 1000, -- Make sure to load this before all the other start plugins.
    config = function()
      ---@diagnostic disable-next-line: missing-fields
      require('tokyonight').setup {
        styles = {
          comments = { italic = false }, -- Disable italics in comments
        },
      }

    end,
  },

  { 'tomasr/molokai', lazy = true },
  { 'fxn/vim-monochrome', lazy = true },
  { 'altercation/vim-colors-solarized', lazy = true },
  { 'NLKNguyen/papercolor-theme', lazy = true },
  { 'morhetz/gruvbox', lazy = true },
  { 'rickhowe/diffunitsyntax', commit = '03a91308e85fef8d555930932b16dab6d1fbf53d' },

  -- Highlight todo, notes, etc in comments
  {
    'folke/todo-comments.nvim',
    event = 'VimEnter',
    dependencies = { 'nvim-lua/plenary.nvim' },
    ---@module 'todo-comments'
    ---@type TodoOptions
    ---@diagnostic disable-next-line: missing-fields
    opts = { signs = false },
  },

  { -- Collection of various small independent plugins/modules
    'nvim-mini/mini.nvim',
    config = function()
      if vim.g.have_nerd_font then
        local icons = require 'mini.icons'
        icons.setup()
        -- Neo-tree and Telescope use the nvim-web-devicons API.
        icons.mock_nvim_web_devicons()
      end

      -- Better Around/Inside textobjects
      --
      -- Examples:
      --  - va)  - [V]isually select [A]round [)]paren
      --  - yiiq - [Y]ank [I]nside [I]+1 [Q]uote
      --  - ci'  - [C]hange [I]nside [']quote
      require('mini.ai').setup {
        -- NOTE: Avoid conflicts with the built-in incremental selection mappings on Neovim>=0.12 (see `:help treesitter-incremental-selection`)
        mappings = {
          around_next = 'aa',
          inside_next = 'ii',
        },
        n_lines = 500,
      }

      -- Add/delete/replace surroundings (brackets, quotes, etc.)
      --
      -- - saiw) - [S]urround [A]dd [I]nner [W]ord [)]Paren
      -- - sd'   - [S]urround [D]elete [']quotes
      -- - sr)'  - [S]urround [R]eplace [)] [']
      require('mini.surround').setup()

      -- Simple and easy statusline.
      --  You could remove this setup call if you don't like it,
      --  and try some other statusline plugin
      local statusline = require 'mini.statusline'
      -- set use_icons to true if you have a Nerd Font
      statusline.setup { use_icons = vim.g.have_nerd_font }

      -- You can configure sections in the statusline by overriding their
      -- default behavior. For example, here we set the section for
      -- cursor location to LINE:COLUMN
      ---@diagnostic disable-next-line: duplicate-set-field
      statusline.section_location = function() return '%2l:%-2v' end
      require('mini.align').setup()
      require('mini.tabline').setup { show_icons = vim.g.have_nerd_font }

      local function set_tabline_highlights()
        local selected = vim.api.nvim_get_hl(0, { name = 'TabLineSel', link = false })
        local normal = vim.api.nvim_get_hl(0, { name = 'Normal', link = false })
        -- A bold-only TabLineSel can inherit an invisible foreground from TabLineFill.
        selected.fg = selected.fg or normal.fg
        selected.ctermfg = selected.ctermfg or normal.ctermfg
        vim.api.nvim_set_hl(0, 'MiniTablineCurrent', selected)
        vim.api.nvim_set_hl(0, 'MiniTablineVisible', selected)
      end
      vim.api.nvim_create_autocmd('ColorScheme', {
        group = vim.api.nvim_create_augroup('dotfiles-tabline', { clear = true }),
        callback = set_tabline_highlights,
      })
      set_tabline_highlights()

      -- ... and there is more!
      --  Check out: https://github.com/nvim-mini/mini.nvim
    end,
  },

  { -- Highlight, edit, and navigate code
    'nvim-treesitter/nvim-treesitter',
    lazy = false,
    build = ':TSUpdate',
    branch = 'master',
    config = function()
      require('dotfiles.treesitter').setup()
    end,
  },

  -- The following comments only work if you have downloaded the kickstart repo, not just copy pasted the
  -- init.lua. If you want these files, they are in the repository, so you can just download them and
  -- place them in the correct locations.

  -- NOTE: Next step on your Neovim journey: Add/Configure additional plugins for Kickstart
  --
  --  Here are some example plugins that I've included in the Kickstart repository.
  --  Uncomment any of the lines below to enable them (you will need to restart nvim).
  --
  -- require 'kickstart.plugins.debug',
  -- require 'kickstart.plugins.indent_line',
  -- require 'kickstart.plugins.lint',
  -- require 'kickstart.plugins.autopairs',
  -- require 'kickstart.plugins.neo-tree',
  -- require 'kickstart.plugins.gitsigns', -- adds gitsigns recommended keymaps

  -- NOTE: The import below can automatically add your own plugins, configuration, etc from `lua/custom/plugins/*.lua`
  --    This is the easiest way to modularize your config.
  --
  --  Uncomment the following line and add your plugins to `lua/custom/plugins/*.lua` to get going.
  -- { import = 'custom.plugins' },
  --
  -- For additional information with loading, sourcing and examples see `:help lazy.nvim-🔌-plugin-spec`
  -- Or use telescope!
  -- In normal mode type `<space>sh` then write `lazy.nvim-plugin`
  -- you can continue same window with `<space>sr` which resumes last telescope search
}, { ---@diagnostic disable-line: missing-fields
  lockfile = lazy_lockfile,
  performance = { rtp = { reset = false } },
  ui = {
    -- If you are using a Nerd Font: set icons to an empty table which will use the
    -- default lazy.nvim defined Nerd Font icons, otherwise define an ASCII table
    icons = vim.g.have_nerd_font and {} or {
      cmd = '[cmd]',
      config = '[cfg]',
      event = '[evt]',
      ft = '[ft]',
      init = '[init]',
      keys = '[keys]',
      plugin = '[plug]',
      runtime = '[rt]',
      require = '[req]',
      source = '[src]',
      start = '[run]',
      task = '[todo]',
      lazy = '[lazy]',
    },
  },
})

vim.opt.runtimepath:remove(shared_vim)
vim.opt.runtimepath:prepend(shared_vim)
vim.cmd.source(shared_vim .. '/config/appearance.vim')

-- The line beneath this is called `modeline`. See `:help modeline`
-- vim: ts=2 sts=2 sw=2 et
