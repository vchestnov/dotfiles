local M = {}

function M.delete_buffers()
  local actions = require 'telescope.actions'
  local state = require 'telescope.actions.state'
  require('telescope.builtin').buffers {
    prompt_title = 'Delete buffers (Tab to mark)',
    sort_mru = true,
    attach_mappings = function(prompt)
      actions.select_default:replace(function()
        local entries = state.get_current_picker(prompt):get_multi_selection()
        if #entries == 0 then
          entries = { state.get_selected_entry() }
        end
        actions.close(prompt)
        for _, entry in ipairs(entries) do
          if vim.api.nvim_buf_is_valid(entry.bufnr) then
            local ok, err = pcall(vim.api.nvim_buf_delete, entry.bufnr, {})
            if not ok then
              vim.notify(tostring(err), vim.log.levels.WARN)
            end
          end
        end
      end)
      return true
    end,
  }
end

function M.project_words()
  local root = vim.fs.root(vim.fn.getcwd(), '.git') or vim.fn.getcwd()
  if vim.fn.executable 'rg' == 0 then
    vim.notify('RGW requires ripgrep', vim.log.levels.ERROR)
    return
  end
  vim.system(
    { 'rg', '--no-filename', '--no-line-number', '--color=never', '-o', '[[:alpha:]_][[:alnum:]_]*', '.' },
    { cwd = root, text = true },
    vim.schedule_wrap(function(result)
      if result.code ~= 0 then
        vim.notify(result.code == 1 and 'No project words found' or vim.trim(result.stderr), vim.log.levels.WARN)
        return
      end
      local actions = require 'telescope.actions'
      local state = require 'telescope.actions.state'
      local words = vim.fn.uniq(vim.fn.sort(vim.split(result.stdout, '\n', { trimempty = true })))
      require('telescope.pickers')
        .new({}, {
          prompt_title = 'Project words',
          finder = require('telescope.finders').new_table { results = words },
          sorter = require('telescope.config').values.generic_sorter {},
          attach_mappings = function(prompt)
            actions.select_default:replace(function()
              local selection = state.get_selected_entry()
              actions.close(prompt)
              if selection then
                require('telescope.builtin').live_grep { cwd = root, default_text = selection.value }
              end
            end)
            return true
          end,
        })
        :find()
    end)
  )
end

function M.grep_word()
  local mode = vim.fn.mode()
  local query = vim.fn.expand '<cword>'
  if mode == 'v' or mode == 'V' or mode == '\022' then
    query = table.concat(
      vim.fn.getregion(vim.fn.getpos 'v', vim.fn.getpos '.', {
        type = mode,
        exclusive = vim.o.selection == 'exclusive',
      }),
      ' '
    )
  end
  query = vim.trim(query)
  if query ~= '' then
    require('telescope.builtin').live_grep { default_text = query }
  end
end

return M
