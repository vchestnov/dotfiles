local M = {}
local wolfram = 'wolfram_research'

function M.setup()
  local install = require 'nvim-treesitter.install'
  local info = require 'nvim-treesitter.info'
  local parsers = require 'nvim-treesitter.parsers'
  local site = vim.fn.stdpath 'data' .. '/site'

  require('nvim-treesitter').setup()
  install.ts_generate_args = { 'generate', '--abi', tostring(vim.treesitter.language_version) }
  require('nvim-treesitter.configs').setup { parser_install_dir = site }
  vim.opt.runtimepath:prepend(site)

  -- Use a different runtime name so a previously installed LumaKernel parser
  -- and its queries cannot be picked up for the Wolfram Research grammar.
  parsers.get_parser_configs()[wolfram] = {
    install_info = {
      url = 'https://github.com/WolframResearch/tree-sitter-wolfram',
      revision = 'bd6b556a247ef8528f7136b616a73207e194d95f',
      files = { 'src/parser.c', 'src/scanner.c' },
    },
    filetype = 'mma',
    tier = 2,
  }
  vim.treesitter.language.register(wolfram, 'mma')
  local wanted = { 'bash', 'c', 'cpp', 'diff', 'html', 'julia', 'lua', 'luadoc', 'markdown', 'markdown_inline', 'python', 'query', 'vim', 'vimdoc' }
  if vim.g.dotfiles_wolfram_treesitter ~= 0 then
    table.insert(wanted, wolfram)
  end
  install.ensure_installed(wanted)

  local group = vim.api.nvim_create_augroup('dotfiles-treesitter', { clear = true })
  vim.api.nvim_create_autocmd('FileType', {
    group = group,
    callback = function(event)
      local buf, ft = event.buf, event.match
      if ft == 'mma' then
        if vim.g.dotfiles_wolfram_treesitter ~= 0 and vim.treesitter.language.add(wolfram, { symbol_name = 'wolfram' }) then
          vim.treesitter.start(buf, wolfram)
          -- The shared comment, indent and completion functions inspect Vim syntax groups.
          vim.bo[buf].syntax = 'mma'
          local spec = require('mini.ai').gen_spec.treesitter
          vim.b[buf].miniai_config = {
            custom_textobjects = {
              ['='] = spec { a = '@assignment.outer', i = '@assignment.inner' },
              F = spec { a = '@call.outer', i = '@call.inner' },
            },
          }
        end
        return
      end

      local name = vim.api.nvim_buf_get_name(buf)
      -- These filetypes and headers supply their own folds or indentation.
      if ft == 'tex' or ft == 'maple' or ft == 'form' or name:sub(-2) == '.h' then
        return
      end
      local lang = vim.treesitter.language.get_lang(ft)
      if not lang then
        return
      end
      if not vim.treesitter.language.add(lang) then
        if
          vim.tbl_contains(parsers.available_parsers(), lang)
          and not vim.tbl_contains(wanted, lang)
          and not vim.tbl_contains(info.installed_parsers(), lang)
        then
          install.ensure_installed { lang }
        end
        return
      end
      vim.treesitter.start(buf, lang)
      if ft ~= 'sh' then
        vim.wo.foldexpr = 'v:lua.vim.treesitter.foldexpr()'
        vim.wo.foldmethod = 'expr'
      end
      if vim.treesitter.query.get(lang, 'indents') then
        vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
      end
    end,
  })
end

return M
