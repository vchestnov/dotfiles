if exists('g:dotfiles_completion_asyncomplete_loaded')
    finish
endif
let g:dotfiles_completion_asyncomplete_loaded = 1

" Tab requests asyncomplete sources on demand.
let g:asyncomplete_enable_for_all = get(g:, 'asyncomplete_enable_for_all', 1)
let g:asyncomplete_auto_popup = get(g:, 'asyncomplete_auto_popup', 0)
let g:asyncomplete_auto_completeopt = get(g:, 'asyncomplete_auto_completeopt', 0)
let g:asyncomplete_matchfuzzy = get(g:, 'asyncomplete_matchfuzzy', 0)

function! s:AsyncompleteSourcePriority(source_name) abort
    return get(asyncomplete#get_source_info(a:source_name), 'priority', 0)
endfunction

function! s:CompareAsyncompleteSources(left, right) abort
    let l:left_priority = s:AsyncompleteSourcePriority(a:left)
    let l:right_priority = s:AsyncompleteSourcePriority(a:right)

    if l:left_priority == l:right_priority
        return a:left ==# a:right ? 0 : (a:left <# a:right ? -1 : 1)
    endif

    return l:left_priority > l:right_priority ? -1 : 1
endfunction

function! s:AsyncompleteFilterItems(source_name, matches, startcol, base) abort
    let l:source = asyncomplete#get_source_info(a:source_name)

    if has_key(l:source, 'filter')
        return call(l:source['filter'], [a:matches, a:startcol, a:base])
    endif

    let l:items = []
    let l:startcols = []

    if empty(a:base)
        let l:items = copy(a:matches['items'])
    elseif get(g:, 'asyncomplete_matchfuzzy', 0) && exists('*matchfuzzypos')
        let l:items = matchfuzzypos(a:matches['items'], a:base, {'key': 'word'})[0]
    else
        for l:item in a:matches['items']
            if stridx(get(l:item, 'word', ''), a:base) == 0
                call add(l:items, l:item)
            endif
        endfor
    endif

    let l:startcols = repeat([a:startcol], len(l:items))
    return [l:items, l:startcols]
endfunction

function! s:SortBySourcePriorityPreprocessor(options, matches) abort
    let l:items = []
    let l:startcols = []
    let l:sources = sort(keys(a:matches), function('s:CompareAsyncompleteSources'))

    for l:source_name in l:sources
        let l:matches = a:matches[l:source_name]
        let l:startcol = l:matches['startcol']
        let l:base = a:options['typed'][l:startcol - 1:]
        let [l:matches, l:columns] = s:AsyncompleteFilterItems(l:source_name, l:matches, l:startcol, l:base)
        call extend(l:items, l:matches)
        call extend(l:startcols, l:columns)
    endfor

    let l:native = get(b:, 'dotfiles_tab_native', {})
    if !empty(l:native) && l:native.lnum == a:options.lnum
                \ && stridx(a:options.typed, l:native.typed) == 0
        let l:base = strpart(a:options.typed, l:native.startcol - 1)
        let l:matches = filter(copy(l:native.items), {_, item ->
            \ stridx(item.word, l:base) == 0
            \ || (l:native.ignorecase && stridx(tolower(item.word), tolower(l:base)) == 0)})
        call extend(l:items, l:matches)
        call extend(l:startcols, repeat([l:native.startcol], len(l:matches)))
    endif
    if empty(l:items)
        return
    endif

    " All items in Vim's popup replace the same span. Keep text before
    " each source's own start column, such as a Wolfram context qualifier.
    let l:startcol = min(l:startcols)
    let l:unique = []
    let l:seen = {}
    for l:index in range(len(l:items))
        let l:prefix = strpart(a:options.typed, l:startcol - 1, l:startcols[l:index] - l:startcol)
        let l:item = copy(l:items[l:index])
        let l:word = l:prefix . l:item.word
        let l:item.word = l:word
        if !has_key(l:seen, l:word)
            let l:seen[l:word] = len(l:unique)
            call add(l:unique, l:item)
        elseif !empty(get(l:item, 'user_data', ''))
            let l:slot = l:seen[l:word]
            let l:previous = l:unique[l:slot]
            if empty(get(l:previous, 'user_data', ''))
                " Keep the higher-ranked source label and the server's edits.
                let l:item.menu = get(l:previous, 'menu', get(l:item, 'menu', ''))
                let l:unique[l:slot] = l:item
            else
                " A server can offer different edits for the same inserted text.
                call add(l:unique, l:item)
            endif
        endif
    endfor
    let a:options['startcol'] = l:startcol
    call asyncomplete#preprocess_complete(a:options, l:unique)
endfunction

if empty(get(g:, 'asyncomplete_preprocessor', []))
    let g:asyncomplete_preprocessor = [function('s:SortBySourcePriorityPreprocessor')]
endif

function! s:CompleteNativeAndAsync() abort
    let l:info = complete_info(['items', 'mode'])
    if empty(l:info.items)
        let l:cancel = l:info.mode ==# 'keyword' ? "\<C-e>" : ''
        call feedkeys(l:cancel . "\<Plug>(asyncomplete_force_refresh)", 'i')
        return
    endif

    let l:ctx = asyncomplete#context()
    let l:startcol = l:ctx.col - strlen(matchstr(l:ctx.typed, '\k\+$'))
    " Show native results immediately and put the menu in complete() mode
    " so asyncomplete can update it when the other sources respond.
    call complete(l:startcol, l:info.items)
    let b:dotfiles_tab_native = {
        \ 'items': l:info.items, 'startcol': l:startcol, 'lnum': l:ctx.lnum,
        \ 'typed': l:ctx.typed, 'ignorecase': &ignorecase,
        \ }
    call feedkeys("\<Plug>(asyncomplete_force_refresh)", 'i')
endfunction

function! DotfilesInsertTab() abort
    if pumvisible() || complete_info(['mode']).mode ==# 'eval'
        return "\<C-n>"
    endif
    unlet! b:dotfiles_tab_native
    let l:before = strpart(getline('.'), 0, col('.') - 1)
    if empty(l:before) || l:before =~# '\s$'
        return "\<Tab>"
    endif
    if l:before =~# "\\%(^\\|[[:space:]'\"[(=,]\\)\\%(/\\|\\~/\\|\\./\\|\\.\\./\\)[^[:space:]'\"]*$"
        return "\<C-x>\<C-f>"
    endif
    if get(b:, 'asyncomplete_enable', 0) && !empty(get(b:, 'asyncomplete_active_sources', []))
        if l:before =~# '\k$' && &completeopt =~# '\<noselect\>'
            return "\<C-n>\<Cmd>call " . expand('<SID>') . "CompleteNativeAndAsync()\<CR>"
        endif
        return "\<Plug>(asyncomplete_force_refresh)"
    endif
    return maparg('<Plug>SuperTabForward', 'i') ==# '' ? "\<C-n>" : "\<Plug>SuperTabForward"
endfunction

augroup dotfiles_asyncomplete
    autocmd!
    autocmd InsertLeave * unlet! b:dotfiles_tab_native
    if get(g:, 'dotfiles_wolfram_completion_enabled', 0)
        autocmd User asyncomplete_setup
            \ if exists('*DotfilesWolframRegisterAsyncompleteSource') |
            \     call DotfilesWolframRegisterAsyncompleteSource() |
            \ endif
    endif
augroup END
