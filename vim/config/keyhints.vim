let s:topics = [
    \ ['lsp', 'LSP'],
    \ ['mathematica', 'Mathematica'],
    \ ['repl', 'REPL'],
    \ ['search', 'Search, buffers, and windows'],
    \ ['editing', 'Editing and completion'],
    \ ]

let s:hints = {
    \ 'lsp': [
    \   [':LspOn', 'Enable LSP for this Vim session'],
    \   [':LspOff', 'Disable LSP for this Vim session'],
    \   [':LspDocumentDiagnostics', 'List diagnostics for this buffer'],
    \ ],
    \ 'mathematica': [
    \   ['<leader>wd', 'Find the Wolfram definition under the cursor'],
    \   ['gf', 'Open a local filename under the cursor'],
    \   ['Ctrl-O', 'Jump back'],
    \   ['Tab (Insert)', 'Complete symbols or paths inside Get["…"]'],
    \   [':MathematicaCleanup', 'Clean up Wolfram source formatting'],
    \   [':WolframRefreshSymbols', 'Refresh symbol caches'],
    \   [':WolframRefreshGetPaths', 'Refresh the Wolfram search path for Get'],
    \ ],
    \ 'repl': [
    \   [':ReplV math-tui', 'Open Mathematica in a vertical terminal split'],
    \   [':ReplH math-tui', 'Open Mathematica in a horizontal terminal split'],
    \   ['F1 (Normal)', 'Send the current paragraph to the REPL'],
    \   ['F1 (Visual)', 'Send the selection to the REPL'],
    \   ['Ctrl-R (math-tui)', 'Search Mathematica command history'],
    \ ],
    \ 'search': [
    \   ['<leader>rg', 'Search for the word under the cursor or selection'],
    \   [':Files', 'Find a file'],
    \   [':Maps', 'Search normal-mode mappings'],
    \   ['<leader>bb', 'Choose an open buffer'],
    \   ['<leader>bd', 'Choose buffers to close'],
    \   ['<leader>bp / <leader>bn', 'Previous or next buffer'],
    \   ['Ctrl-H/J/K/L (Normal)', 'Move between windows'],
    \ ],
    \ 'editing': [
    \   ['Tab (Insert)', 'Open or cycle the completion menu'],
    \   ['Ctrl-J / Ctrl-K (menu)', 'Select the next or previous match'],
    \   ['Enter (menu)', 'Accept the selected match'],
    \   ['Ctrl-E (menu)', 'Dismiss completion'],
    \   ['gcc / gc (Visual)', 'Toggle comments on the line or selection'],
    \   ['F5', 'Trim trailing whitespace'],
    \ ],
    \ }

function! s:HintLines(topic) abort
    let l:rows = s:hints[a:topic]
    let l:lines = []
    if a:topic ==# 'lsp'
        let l:status = get(g:, 'dotfiles_lsp_enabled', 0)
            \ ? 'LSP is enabled. Actions depend on the attached server.'
            \ : 'LSP is off. Run :LspOn to enable it.'
        let l:lines = [l:status, '']
        if exists('*DotfilesLspKeyHints')
            let l:rows = l:rows + DotfilesLspKeyHints()
        endif
    endif

    let l:leader = get(g:, 'mapleader', '\')
    let l:leader = l:leader ==# ' ' ? 'Space' : l:leader
    let l:leader_label = escape(l:leader, '\&~') . ' '
    let l:keys = map(copy(l:rows), {_, row -> substitute(row[0], '<leader>', l:leader_label, 'g')})
    let l:width = max(map(copy(l:keys), 'strdisplaywidth(v:val)'))
    for l:index in range(len(l:rows))
        call add(l:lines, printf('%-*s  %s', l:width, l:keys[l:index], l:rows[l:index][1]))
    endfor
    return l:lines
endfunction

function! s:OpenSelectedTopic(id, choice) abort
    if a:choice > 0
        call s:OpenKeyHints(s:topics[a:choice - 1][0])
    endif
endfunction

function! s:FilterHintPage(id, key) abort
    if a:key ==# "\<BS>"
        call popup_close(a:id)
        call s:OpenKeyHints('')
        return 1
    endif
    return popup_filter_menu(a:id, a:key)
endfunction

function! s:OpenKeyHints(topic) abort
    let l:topic = tolower(a:topic)
    let l:titles = map(copy(s:topics), 'v:val[1]')
    if empty(l:topic)
        if exists('*popup_menu')
            call popup_menu(l:titles, {
                \ 'title': ' Vim keymaps · Enter to open · Esc to close ',
                \ 'callback': function('s:OpenSelectedTopic'),
                \ })
        else
            echo 'Keymap topics: ' . join(l:titles, ', ') . "\nUse :KeyHints {topic}."
        endif
        return
    endif

    let l:index = index(map(copy(s:topics), 'v:val[0]'), l:topic)
    if l:index < 0
        echoerr 'Unknown keymap topic: ' . a:topic
        return
    endif
    let l:lines = s:HintLines(l:topic)
    if exists('*popup_menu')
        call popup_menu(l:lines, {
            \ 'title': ' ' . l:titles[l:index] . ' · Backspace for topics · Esc to close ',
            \ 'filter': function('s:FilterHintPage'),
            \ 'wrap': 1,
            \ })
    else
        echo join(l:lines, "\n")
    endif
endfunction

function! s:CompleteKeyHints(lead, cmdline, cursor) abort
    return filter(map(copy(s:topics), 'v:val[0]'), 'stridx(v:val, a:lead) == 0')
endfunction

command! -nargs=? -complete=customlist,<SID>CompleteKeyHints KeyHints call s:OpenKeyHints(<q-args>)
nnoremap <silent> <leader>? <Cmd>KeyHints<CR>
