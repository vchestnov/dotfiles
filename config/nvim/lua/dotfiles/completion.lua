local M = {}

local symbol_pattern = vim.regex [[[$[:alnum:]`]\+$]]
local path_pattern = vim.regex [[\%(^\|[[:space:]'"[(=,]\)\%(/\|\~/\|\./\|\.\./\)[^[:space:]'"]*$]]
local ranks = { ['[file]'] = 1, ['[project]'] = 2, ['[System`]'] = 4, ['[wolfram]'] = 5 }

function M.new()
  return setmetatable({}, { __index = M })
end

function M:get_completions(ctx, callback)
  local row, col = ctx.cursor[1], ctx.cursor[2]
  local before = ctx.line:sub(1, col)
  local first = symbol_pattern:match_str(before)
  local items, seen = {}, {}
  if first and col - first >= 2 then
    local prefix = before:sub(first + 1)
    local position = { col = col + 1, lnum = row }
    for _, scope in ipairs { 'buffer', 'project', 'library' } do
      for _, match in ipairs(vim.fn.DotfilesWolframSymbolMatches(scope, prefix, position)) do
        if not seen[match.word] then
          seen[match.word] = true
          items[#items + 1] = {
            label = match.word,
            labelDetails = { description = match.menu },
            dotfiles_rank = ranks[match.menu],
            sortText = ('%06d'):format(#items),
            textEdit = {
              newText = match.word,
              range = { start = { line = row - 1, character = first }, ['end'] = { line = row - 1, character = col } },
            },
          }
        end
      end
    end
  end
  callback { items = items, is_incomplete_forward = true, is_incomplete_backward = true }
end

function M.rank(left, right)
  if vim.bo.filetype ~= 'mma' then
    return
  end
  local function priority(item)
    return item.dotfiles_rank or (item.source_id == 'lsp' and 3 or 6)
  end
  local a, b = priority(left), priority(right)
  if a ~= b then
    return a < b
  end
  if left.dotfiles_rank and right.dotfiles_rank and left.sortText ~= right.sortText then
    return left.sortText < right.sortText
  end
end

local function native_popup(key)
  return function()
    if vim.fn.pumvisible() ~= 1 then
      return
    end
    vim.api.nvim_feedkeys(vim.keycode(key), 'in', false)
    return true
  end
end

M.keymap = {
  preset = 'default',
  ['<Tab>'] = {
    native_popup '<C-n>',
    'select_next',
    'snippet_forward',
    function(cmp)
      if vim.bo.filetype == 'mma' and vim.fn.DotfilesWolframInGet() == 1 then
        vim.api.nvim_feedkeys(vim.keycode '<Cmd>call DotfilesWolframCompleteGet()<CR>', 'in', false)
        return true
      end
      local before = vim.api.nvim_get_current_line():sub(1, vim.api.nvim_win_get_cursor(0)[2])
      if before == '' or before:match '%s$' then
        return
      end
      if path_pattern:match_str(before) then
        vim.api.nvim_feedkeys(vim.keycode '<C-x><C-f>', 'in', false)
        return true
      end
      return cmp.show()
    end,
    'fallback',
  },
  ['<S-Tab>'] = { native_popup '<C-p>', 'select_prev', 'snippet_backward', 'fallback' },
  ['<C-j>'] = { native_popup '<C-n>', 'select_next', 'fallback' },
  ['<C-k>'] = { native_popup '<C-p>', 'select_prev', 'fallback' },
  ['<CR>'] = { native_popup '<C-y>', 'accept', 'fallback' },
}

return M
