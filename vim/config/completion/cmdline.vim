set wildmenu
set wildmode=full
set wildoptions+=pum

" Keep generated and binary files available after ordinary source files.
set suffixes+=.bak,~,.swp,.o,.obj,.pyc
set suffixes+=.pdf,.nb,.mx,.wxf,.dvi,.a,.so,.class

function! s:GitIgnoredPatterns() abort
    silent let l:root = system('git rev-parse --show-toplevel 2>/dev/null')
    if v:shell_error
        return []
    endif
    let l:root = substitute(l:root, '\n$', '', '')

    " Matching mode lists an ignored directory as one entry. Git also
    " accounts for nested rules, exceptions and files already tracked.
    silent let l:status = system('git --no-optional-locks status --porcelain=v1 -z'
        \ . ' --no-renames --ignore-submodules=all --untracked-files=normal --ignored=matching 2>/dev/null')
    if v:shell_error
        return []
    endif

    let l:patterns = []
    " Vim's system() converts the NUL record separators to SOH.
    for l:entry in split(l:status, "\x01")
        if l:entry[:2] ==# '!! '
            let l:path = escape(l:root . '/' . l:entry[3:], '\?[]{},^$')
            let l:path = substitute(l:path, '[*]', '[*]', 'g')
            if l:path[-1:] ==# '/'
                call extend(l:patterns, [l:path[:-2], l:path . '*'])
            else
                call add(l:patterns, l:path)
            endif
        endif
    endfor
    return l:patterns
endfunction

function! s:ApplyGitWildignore() abort
    if exists('s:saved_wildignore') || !executable('git')
        \ || index(['file', 'file_in_path', 'dir', 'dir_in_path'], getcmdcompltype()) < 0
        return
    endif
    let s:saved_wildignore = &wildignore
    let l:patterns = s:GitIgnoredPatterns()
    if !empty(l:patterns)
        let &wildignore .= (empty(&wildignore) ? '' : ',') . join(l:patterns, ',')
    endif
endfunction

function! s:RestoreWildignore() abort
    if exists('s:saved_wildignore')
        let &wildignore = s:saved_wildignore
        unlet s:saved_wildignore
    endif
endfunction

" Apply once per filename prompt, then restore before running the command.
augroup dotfiles_cmdline_completion
    autocmd!
    if exists('*getcmdcompltype')
        autocmd CmdlineChanged : call s:ApplyGitWildignore()
        autocmd CmdlineLeave : call s:RestoreWildignore()
    endif
augroup END
