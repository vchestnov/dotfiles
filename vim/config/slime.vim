if exists('g:dotfiles_slime_config_loaded')
    finish
endif
let g:dotfiles_slime_config_loaded = 1

" Slime/REPL controls:
" - configures vim-slime to target Vim terminal splits
" - provides vertical/horizontal :Repl commands
" - adds file-backed multiline send helpers for Mathematica and Asir

let g:slime_target = 'vimterminal'
let g:slime_paste_file = '/tmp/.slime_paste'
let g:slime_python_ipython = 1
let g:slime_mma_paste_index = 0
let g:slime_asir_paste_index = 0

function! _EscapeText_mma(text)
    let text = substitute(a:text, "\n*$", "", "")
    if count(text, "\n") >= 2
        let file = printf('/tmp/.seva.slime.%c.m', 97 + g:slime_mma_paste_index)
        let g:slime_mma_paste_index = (g:slime_mma_paste_index + 1) % 26
        call writefile(split(a:text, "\n"), file, 'b')
        return ['Get["' . file . '"]' . "\n"]
    else
        return [text . "\n"]
    endif
endfunction

function! _EscapeText_mmaCodeInspect(text)
    echo 'mmaCodeInspect'
    let text = substitute(a:text, "\n*$", "", "")
    if count(text, "\n") >= 2
        let file = printf('/tmp/.seva.slime.%c.m', 97 + g:slime_mma_paste_index)
        let g:slime_mma_paste_index = (g:slime_mma_paste_index + 1) % 26
        call writefile(split(a:text, "\n"), file, 'b')
        return ['ReadString["' . file . '"] // CodeInspect' . "\n"]
    else
        return ['"' . text . '" // CodeInspect' . "\n"]
    endif
endfunction

function! _EscapeText_asir(text)
    let text = substitute(a:text, "\n*$", "", "")
    if count(text, "\n") >= 2
        let file = printf('/tmp/.seva.slime.%c.rr', 97 + g:slime_asir_paste_index)
        let g:slime_asir_paste_index = (g:slime_asir_paste_index + 1) % 26
        call writefile(add(split(a:text, "\n"), 'end$'), file, 'b')
        return ['load("' . file . '");' . "\n"]
    else
        return [text . "\n"]
    endif
endfunction

function! ReplV(first, ...)
    let l:size = a:first =~# '^\d\+$' ? str2nr(a:first) : 0

    if l:size <= 0
       let l:size = 120
       let l:command = join([a:first] + a:000)
    else
        let l:command = join(a:000)
    endif

    let l:oldbuf = bufnr('%')
    exec 'vert botright term ++cols=' . l:size . ' ++close ' . l:command

    let g:slime_target = 'vimterminal'
    call setbufvar(l:oldbuf, 'slime_config', {'bufnr': bufnr('%')})

    exec 'vert resize ' . l:size
    setlocal winfixwidth
    wincmd p
endfunction

function! ReplH(first, ...) abort
    let l:size = a:first =~# '^\d\+$' ? str2nr(a:first) : 0

    if l:size <= 0
        let l:size = 25
        let l:command = join([a:first] + a:000)
    else
        let l:command = join(a:000)
    endif

    let l:oldbuf = bufnr('%')
    exec 'botright term ++rows=' . l:size . ' ++close ' . l:command

    let g:slime_target = 'vimterminal'
    call setbufvar(l:oldbuf, 'slime_config', {'bufnr': bufnr('%')})

    exec 'resize ' . l:size
    setlocal winfixheight
    wincmd p
endfunction

let s:repl_size_prefix = '^\d\+\%(\s\+\|$\)'

function! s:RunRepl(Open, args) abort
    let l:prefix = matchstr(a:args, s:repl_size_prefix)
    if str2nr(l:prefix) > 0
        call a:Open(trim(l:prefix), strpart(a:args, strlen(l:prefix)))
    else
        call a:Open(a:args)
    endif
endfunction

function! s:CompleteRepl(lead, line, cursor) abort
    let l:line = strpart(a:line, 0, a:cursor)
    let l:args = strpart(l:line, matchend(l:line, '\C\<Rep\%[l][VH]\?\s\+'))
    let l:prefix = matchstr(l:args, s:repl_size_prefix)
    if str2nr(l:prefix) > 0
        if l:prefix ==# a:lead
            return []
        endif
        let l:args = strpart(l:args, strlen(l:prefix))
    endif

    " Use Vim's :! completion for executables and then for filename arguments.
    return map(getcompletion('!' . l:args, 'cmdline', 1), 'fnameescape(v:val)')
endfunction

command! -nargs=* -complete=customlist,<SID>CompleteRepl Repl call <SID>RunRepl(function('ReplV'), <q-args>)
command! -nargs=* -complete=customlist,<SID>CompleteRepl ReplV call <SID>RunRepl(function('ReplV'), <q-args>)
command! -nargs=* -complete=customlist,<SID>CompleteRepl ReplH call <SID>RunRepl(function('ReplH'), <q-args>)

" REPL interaction key bindings:
" - F1 sends the current paragraph or visual selection
" - F2 is intentionally left free for other buffer-local text objects
xmap <F1> <Plug>SlimeRegionSend
nmap <F1> <Plug>SlimeParagraphSend
