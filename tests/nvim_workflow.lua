-- Run with the dotfiles Neovim profile and its parser installed:
-- nvim --headless -i NONE -u "$HOME/.config/nvim/init.lua" -l tests/nvim_workflow.lua
local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp .. '/.git', 'p')
local function write(name, lines)
  local path = tmp .. '/' .. name
  assert(vim.fn.writefile(lines, path) == 0)
  return path
end

local function check()
  vim.o.verbose = 0
  vim.api.nvim_exec_autocmds('VimEnter', {})
  vim.cmd.colorscheme 'molokai'
  local fill = vim.api.nvim_get_hl(0, { name = 'TabLineFill', link = false })
  for _, group in ipairs { 'MiniTablineCurrent', 'MiniTablineVisible' } do
    local label = vim.api.nvim_get_hl(0, { name = group, link = false })
    assert(label.fg and label.fg ~= (label.bg or fill.bg), group .. ' must have a visible foreground')
  end
  assert(require('mini.tabline').config.show_icons == vim.g.have_nerd_font)
  if vim.g.have_nerd_font then
    local glyph = require('nvim-web-devicons').get_icon 'probe.lua'
    assert(glyph == require('mini.icons').get('file', 'probe.lua') and vim.fn.char2nr(glyph) > 127)
  end

  local source = write('sample.m', {
    '(* ::Section:: *)',
    '(*Example*)',
    'f[m:(_List | _SparseArray)] :=',
    '  RightComposition[',
    '    First,',
    '    (#[[1]] &)',
    '  ][m];',
    'ProbeFirst[x_] := x;',
    '(* ProbeCommentOnly[x_] := x; *)',
    'Probe',
  })
  vim.cmd.edit(vim.fn.fnameescape(source))
  local parser = assert(vim.treesitter.get_parser(0))
  assert(parser:lang() == 'wolfram_research')
  assert(vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()])
  assert(not parser:parse()[1]:root():has_error())
  assert(vim.bo.syntax == 'mma' and vim.bo.indentexpr:find('MathematicaIndent', 1, true))
  assert(vim.wo.foldexpr:find('MathematicaFolds', 1, true) and vim.fn.exists ':MathematicaCleanup' == 2)

  vim.api.nvim_win_set_cursor(0, { 4, 3 })
  local assignment = require('mini.ai').find_textobject('a', '=')
  assert(assignment and assignment.from.line == 3 and assignment.to.line == 7, vim.inspect(assignment))

  vim.g.wolfram_definition_query_runtime_path = 0
  vim.g.wolfram_definition_search_paths = {}
  vim.api.nvim_buf_set_lines(0, 7, 8, false, { 'ProbeUnsaved[x_] := x;' })
  write('saved.wls', { 'ProbeProject[x_] := x;' })
  local completion = require('dotfiles.completion').new()
  local context = { cursor = { 10, 5 }, line = 'Probe' }
  assert(
    vim.wait(2500, function()
      local ready = false
      completion:get_completions(context, function(response)
        ready = vim.iter(response.items):any(function(item)
          return item.label == 'ProbeProject'
        end)
      end)
      return ready
    end, 25),
    'Wolfram project symbol scan did not complete'
  )
  completion:get_completions(context, function(response)
    local matches = vim.tbl_map(function(item)
      return item.label
    end, response.items)
    assert(matches[1] == 'ProbeUnsaved')
    assert(vim.tbl_contains(matches, 'ProbeFirst'))
    assert(vim.tbl_contains(matches, 'ProbeProject'))
    assert(not vim.tbl_contains(matches, 'ProbeCommentOnly'))
    assert(response.items[1].labelDetails.description == '[file]')
    assert(response.items[1].textEdit.range.start.character == 0)
  end)

  local pkg = write('WolframMigrationProbePackage.wl', { 'test = 1;' })
  local input = 'Get["WolframMigrationProbe'
  vim.api.nvim_buf_set_lines(0, -1, -1, false, { input })
  vim.api.nvim_win_set_cursor(0, { 11, #input - 1 })
  assert(vim.wait(1000, function()
    return #vim.api.nvim_get_autocmds { event = 'InsertEnter' } > 0
  end))
  vim.api.nvim_feedkeys(vim.keycode 'a<Tab><C-n><CR><Esc>', 'xt', false)
  local line = vim.api.nvim_buf_get_lines(0, 10, 11, false)[1]
  assert(line == 'Get["' .. pkg, line)

  local buf = vim.api.nvim_get_current_buf()
  vim.cmd.ReplH '5 cat'
  assert(vim.b[buf].slime_config.jobid > 0)

  vim.cmd.edit(vim.fn.fnameescape(write('report.tex', { '\\documentclass{article}', '\\section{One}' })))
  assert(vim.fn.exists ':TexView' == 2 and vim.wo.foldmethod == 'expr' and vim.wo.wrap)
  vim.cmd.edit(vim.fn.fnameescape(write('probe.prc', { '* FORM' })))
  assert(vim.bo.filetype == 'form' and vim.wo.foldmethod == 'marker')
  assert(vim.fn.exists ':BDelete' == 2 and vim.fn.exists ':RGW' == 2)
  assert(vim.fn.exists ':RefreshSSHAuthSock' == 2 and vim.fn.exists ':GreyscaleToggle' == 2)
  assert(not vim.lsp.is_enabled 'clangd')
  vim.g.dotfiles_disable_wolfram_lsp = 1
  vim.cmd.LspOn()
  assert(vim.lsp.is_enabled 'clangd')
  vim.cmd.LspOff()
  assert(not vim.lsp.is_enabled 'clangd')
end

local cache_root = vim.env.XDG_CACHE_HOME
vim.env.XDG_CACHE_HOME = tmp .. '/cache'
local cache_dir = vim.fn.stdpath 'cache' .. '/wolfram'
vim.fn.mkdir(cache_dir, 'p')
vim.fn.writefile({ 'Integrate', 'Print' }, cache_dir .. '/wolfram-system-symbols.txt')
vim.fn.writefile({ tmp .. '/library' }, cache_dir .. '/wolfram-get-paths.txt')
local ok, err = xpcall(check, debug.traceback)
vim.env.XDG_CACHE_HOME = cache_root
vim.fn.delete(tmp, 'rf')
if not ok then
  io.stderr:write(err .. '\n')
  vim.cmd 'cquit'
end
io.stdout:write 'Neovim workflow checks passed\n'
vim.cmd 'qa!'
