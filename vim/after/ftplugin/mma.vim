setlocal suffixes+=.nb,.mx
setlocal suffixesadd+=.wl,.m
setlocal expandtab
setlocal shiftwidth=4
setlocal softtabstop=4
setlocal tabstop=4

setlocal comments=s1:(*,mb:*,ex:*)
setlocal formatoptions+=rq

function! s:FormatMathematicaComment() abort
    if mode() =~# '^[iR]'
        return 1
    endif

    let l:first = v:lnum
    let l:count = v:count
    let l:last = l:first + l:count - 1
    let l:lines = getline(l:first, l:last)
    if l:lines[0] !~# '^\s*(\*' || l:lines[-1] !~# '\*)\s*$'
        return 1
    endif

    let l:indent = matchstr(l:lines[0], '^\s*')
    let l:syntax = map(synstack(l:first, strlen(l:indent) + 1), 'synIDattr(v:val, "name")')
    if index(l:syntax, 'mmaString') >= 0 || count(l:syntax, 'mmaComment') > 1
        return 0
    endif

    " Keep notebook markers, function documentation and nested blocks intact.
    let l:lines[0] = strpart(l:lines[0], strlen(l:indent) + 2)
    let l:lines[-1] = substitute(l:lines[-1], '\*)\s*$', '', '')
    if l:lines[0] =~# '^\%(\*\|\s*::\)' || match(l:lines, '(\*\|\*)') >= 0
        return 0
    endif

    let l:body = [trim(l:lines[0])]
    for l:line in l:lines[1:]
        call add(l:body, trim(substitute(l:line, '^\s*\*\ze\%(\s\|$\)', '', '')))
    endfor
    if empty(l:body[0])
        call remove(l:body, 0)
    endif
    if !empty(l:body) && empty(l:body[-1])
        call remove(l:body, -1)
    endif
    if empty(l:body)
        return 0
    endif

    let l:leader = l:indent . ' *'
    let l:formatted = [l:indent . '(*']
        \ + map(l:body, {_, line -> empty(line) ? l:leader : l:leader . ' ' . line})
        \ + [l:leader . ')']
    call setline(l:first, l:formatted[:l:count - 1])
    if len(l:formatted) > l:count
        undojoin
        call append(l:last, l:formatted[l:count :])
    elseif len(l:formatted) < l:count
        undojoin
        call deletebufline('%', l:first + len(l:formatted), l:last)
    endif

    " Use Vim's paragraph wrapping on the body, keeping the delimiters separate.
    let l:line_count = line('$')
    call cursor(l:first + 1, 1)
    let l:joinspaces = &joinspaces
    try
        noautocmd set nojoinspaces
        undojoin
        execute 'normal! ' . len(l:body) . 'gw_'
    finally
        noautocmd let &joinspaces = l:joinspaces
    endtry
    call cursor(l:first + len(l:formatted) - 1 + line('$') - l:line_count, strlen(l:leader))
    return 0
endfunction

setlocal formatexpr=<SID>FormatMathematicaComment()
let b:undo_ftplugin = get(b:, 'undo_ftplugin', '') . ' | setlocal comments< formatoptions< formatexpr<'

let s:heading_ranks = {'Chapter': 1, 'Section': 2, 'Subsection': 3, 'Subsubsection': 4}
let s:heading_pattern = '\C^\s*(\*\s*::\zs\%(' . join(keys(s:heading_ranks), '\|') . '\)\ze::.*\*)\s*$'

function! s:UpdateMathematicaFoldCache() abort
    if get(b:, 'mma_fold_tick', -1) == b:changedtick
        return
    endif

    let l:lines = getline(1, '$')
    let l:levels = [0]
    let l:ranks = []
    let l:active_ranks = []
    let l:start = 0
    let l:heading = match(l:lines, s:heading_pattern)
    while l:heading >= 0
        call extend(l:levels, repeat([len(l:active_ranks)], l:heading - l:start))
        let l:style = matchstr(l:lines[l:heading], s:heading_pattern)
        let l:rank = s:heading_ranks[l:style]

        " Count actual ancestors so skipped heading styles leave no extra folds.
        while !empty(l:active_ranks) && l:active_ranks[-1] >= l:rank
            call remove(l:active_ranks, -1)
        endwhile
        call add(l:active_ranks, l:rank)
        call add(l:levels, '>' . len(l:active_ranks))
        call add(l:ranks, l:rank)
        let l:start = l:heading + 1
        let l:heading = match(l:lines, s:heading_pattern, l:start)
    endwhile
    call extend(l:levels, repeat([len(l:active_ranks)], len(l:lines) - l:start))

    let b:mma_fold_levels = l:levels
    let b:mma_fold_hierarchy_changed = get(b:, 'mma_fold_hierarchy_changed', 0)
        \ || l:ranks != get(b:, 'mma_fold_ranks', l:ranks)
    let b:mma_fold_ranks = l:ranks
    let b:mma_fold_tick = b:changedtick
endfunction

function! s:MathematicaFolds() abort
    call s:UpdateMathematicaFoldCache()
    return b:mma_fold_levels[v:lnum]
endfunction

function! s:RefreshMathematicaFolds() abort
    call s:UpdateMathematicaFoldCache()
    if !b:mma_fold_hierarchy_changed
        return
    endif
    let b:mma_fold_hierarchy_changed = 0

    " A heading edit can change the depth of folds outside Vim's edited range.
    let l:foldexpr = expand('<SID>') . 'MathematicaFolds()'
    for l:winid in win_findbuf(bufnr('%'))
        let l:tabnr = win_id2tabwin(l:winid)[0]
        if gettabwinvar(l:tabnr, l:winid, '&foldexpr') ==# l:foldexpr
            call win_execute(l:winid, 'let &l:foldexpr = &l:foldexpr')
        endif
    endfor
endfunction

function! MathematicaFoldText()
    let foldsize = (v:foldend - v:foldstart)
    let line = substitute(getline(v:foldstart + 1), '(\*\|\*)', '', 'g')
    let offset = 6
    "let line = getline(v:foldstart + 1)
    return repeat("+", v:foldlevel) . repeat(" ", offset - len(foldsize) - v:foldlevel) . foldsize . ': ' . line
endfunction

" Resolve the helper through the real checkout when ~/.vim is a symlink.
let s:mathematica_formatter = fnamemodify(resolve(expand('<sfile>:p')), ':h:h:h:h')
    \ . '/scripts/lib/mathematica-format.py'

function! s:MathematicaClean() abort
    if !executable('python3') || !filereadable(s:mathematica_formatter)
        echoerr 'MathematicaCleanup needs python3 and scripts/lib/mathematica-format.py'
        return
    endif

    let l:view = winsaveview()
    try
        " Prepare the text without changing the buffer if the helper fails.
        let l:lines = []
        for l:line in getline(1, '$')
            if l:line =~# '^\s*(\*\s*::Input::.\{-}::\s*\*)\s*$'
                continue
            endif
            if l:line =~# '^\s*(\*\s*::'
                let l:line = substitute(l:line, '::Initialization', '', 'g')
            endif
            if l:line =~# '^\s*(\*[^:]'
                let l:line = substitute(l:line, '(\*\s*', '(* ', '')
                let l:line = substitute(l:line, '\s*\*)', ' *)', '')
            endif
            call add(l:lines, l:line)
        endfor
        let l:request = {'lines': l:lines, 'tabstop': 4, 'shiftwidth': 4}
        let l:command = join(map([exepath('python3'), s:mathematica_formatter], 'shellescape(v:val)'), ' ')
        let l:output = system(l:command, json_encode(l:request))
        if v:shell_error != 0
            throw 'formatter failed: ' . trim(l:output)
        endif
        let l:formatted = json_decode(l:output)
        if type(l:formatted) != v:t_list
            throw 'formatter returned invalid output'
        endif
        if empty(l:formatted)
            let l:formatted = ['']
        endif

        setlocal expandtab shiftwidth=4 softtabstop=4 tabstop=4
        call setline(1, l:formatted)
        if line('$') > len(l:formatted)
            undojoin
            call deletebufline('%', len(l:formatted) + 1, '$')
        endif
    catch
        echoerr 'MathematicaCleanup: ' . v:exception
    finally
        call winrestview(l:view)
    endtry
endfunction

setlocal foldmethod=expr
setlocal foldexpr=<SID>MathematicaFolds()
setlocal foldtext=MathematicaFoldText()

augroup dotfiles_mathematica_folds
    autocmd! * <buffer>
    autocmd TextChanged,TextChangedI,TextChangedP <buffer> call <SID>RefreshMathematicaFolds()
augroup END

nnoremap <buffer> <leader>wd :WolframGotoDefinition<CR>
command! -buffer MathematicaClean call <SID>MathematicaClean()
command! -buffer MathematicaCleanup call <SID>MathematicaClean()
command! -buffer MmaClean call <SID>MathematicaClean()
command! -buffer MmaCleanup call <SID>MathematicaClean()
