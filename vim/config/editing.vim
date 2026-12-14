" Visual-search selected text
vnoremap // y/\V<C-r>=escape(@", '/\')<CR><CR>

" Trim trailing whitespace
function! s:TrimWhitespace() abort
    let l:save = winsaveview()
    silent! %s/\s\+$//e
    call winrestview(l:save)
endfunction
nnoremap <F5> :call <SID>TrimWhitespace()<CR>

" Safer :Remove wrapper
command! -complete=file -nargs=1 Remove
    \ echo 'Remove: ' . <q-args> . ' ' . (delete(<q-args>) == 0 ? 'SUCCEEDED' : 'FAILED')

if executable('rg')
    set grepprg=rg\ --vimgrep\ --smart-case
    set grepformat=%f:%l:%c:%m
endif

" Soft-wrap helper for prose buffers
function! Prose() abort
    if !exists('b:dotfiles_prose_state')
        let b:dotfiles_prose_state = {
            \ 'wrap': &l:wrap,
            \ 'linebreak': &l:linebreak,
            \ 'textwidth': &l:textwidth,
            \ 'expandtab': &l:expandtab,
            \ 'maps': {},
            \ }
        for key in ['j', 'k']
            let mapping = maparg(key, 'n', 0, 1)
            let b:dotfiles_prose_state.maps[key] = get(mapping, 'buffer', 0) ? mapping : {}
        endfor
    endif

    setlocal wrap linebreak textwidth=0 expandtab
    nnoremap <buffer> j gj
    nnoremap <buffer> k gk
endfunction

function! NoProse() abort
    if !exists('b:dotfiles_prose_state')
        return
    endif

    let state = b:dotfiles_prose_state
    let &l:wrap = state.wrap
    let &l:linebreak = state.linebreak
    let &l:textwidth = state.textwidth
    let &l:expandtab = state.expandtab
    for key in ['j', 'k']
        execute 'silent! nunmap <buffer> ' . key
        if !empty(state.maps[key])
            call mapset('n', 0, state.maps[key])
        endif
    endfor
    unlet b:dotfiles_prose_state
endfunction

command! -bar Prose call Prose()
command! -bar NoProse call NoProse()

augroup dotfiles_tex
    autocmd!
    autocmd FileType tex setlocal nocursorline nornu number relativenumber
    autocmd FileType tex call Prose()
    autocmd FileType tex let b:undo_ftplugin = get(b:, 'undo_ftplugin', '') . ' | call NoProse()'
augroup END

" Marker folds used in FORM files
augroup dotfiles_marker_folds
    autocmd!
    autocmd BufNewFile,BufRead *.frm,*.prc,*.h setlocal foldmethod=marker foldmarker=#[,#]
augroup END

" Custom folds for sectioned shell scripts (e.g. bootstrap.sh)
function! DotfilesFoldShellSectionHeaders(lnum) abort
    let l:line = getline(a:lnum)
    if l:line =~# '^#\s*\(SECTION \d\+:\|INTRO\|SETUP\|SUMMARY\|OUTRO\)'
        return '>1'
    endif
    return '='
endfunction

augroup dotfiles_shell_folds
    autocmd!
    autocmd FileType sh setlocal foldmethod=expr
    autocmd FileType sh setlocal foldexpr=DotfilesFoldShellSectionHeaders(v:lnum)
    autocmd FileType sh setlocal foldtext=getline(v:foldstart)
    autocmd FileType sh setlocal foldlevel=0
augroup END

function! RefreshSSHAuthSock() abort
    let l:resolver = expand('~/.local/bin/ssh-agent-socket')
    if !executable(l:resolver)
        echom 'RefreshSSHAuthSock: resolver missing; run makesymlinks.sh server'
        return
    endif
    silent let l:output = system(shellescape(l:resolver))
    if v:shell_error
        echom 'RefreshSSHAuthSock: ' . trim(l:output)
        return
    endif
    let l:sock = substitute(l:output, '\n\+$', '', '')
    if l:sock =~# '[\r\n]' || getftype(l:sock) !=# 'socket'
        echom 'RefreshSSHAuthSock: resolver returned an invalid socket'
        return
    endif
    if $SSH_AUTH_SOCK !=# l:sock
        let $SSH_AGENT_PID = ''
    endif
    let $SSH_AUTH_SOCK = l:sock
    echom 'SSH_AUTH_SOCK set to ' . l:sock
endfunction
command! RefreshSSHAuthSock call RefreshSSHAuthSock()
