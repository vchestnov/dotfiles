if exists('g:dotfiles_wolfram_config_loaded')
    finish
endif
let g:dotfiles_wolfram_config_loaded = 1

if !exists('g:wolfram_definition_search_paths')
    let g:wolfram_definition_search_paths = ['~/.local/share/Wolfram/ApplicationData/Applications']
endif
if !exists('g:wolfram_definition_query_runtime_path')
    let g:wolfram_definition_query_runtime_path = 1
endif
if !exists('g:wolfram_definition_path_exclude_patterns')
    let g:wolfram_definition_path_exclude_patterns = [
        \ '/Documentation/',
        \ '/SystemFiles/Data/',
        \ '/SystemFiles/Links/',
        \ ]
endif

function! s:WolframCacheFile(name) abort
    if has('nvim')
        return stdpath('cache') . '/wolfram/' . a:name
    endif
    let l:cache_root = expand($XDG_CACHE_HOME !=# '' ? $XDG_CACHE_HOME : '~/.cache')
    return l:cache_root . '/vim/' . a:name
endfunction

function! s:WolframRuntimePathsCacheFile() abort
    return s:WolframCacheFile('wolfram-runtime-paths.txt')
endfunction

function! s:WolframPathQueryCode() abort
    return join([
        \ 'WriteString[$Output, "__WOLFRAM_PATH_BEGIN__\n"]',
        \ 'Scan[If[StringQ[#], WriteString[$Output, # <> "\n"]] &, Flatten[$Path]]',
        \ 'WriteString[$Output, "__WOLFRAM_PATH_END__\n"]',
        \ 'Exit[]',
        \ ], '; ')
endfunction

function! s:WolframQueryCommand(code, clean) abort
    let l:init_flags = a:clean ? ['-noinit'] : []
    for l:kernel in ['WolframKernel', 'wolfram']
        if executable(l:kernel)
            return [l:kernel] + l:init_flags + [
                \ '-noprompt', '-nopaclet', '-nostartuppaclets', '-noicon', '-run', a:code]
        endif
    endfor
    if executable('wolframscript')
        return ['wolframscript', '-code', a:code]
    endif
    return executable('math') ? ['math'] + l:init_flags + ['-noprompt', '-run', a:code] : []
endfunction

function! s:WolframQueryLines(output, key) abort
    let l:start = index(a:output, '__WOLFRAM_' . a:key . '_BEGIN__')
    let l:end = index(a:output, '__WOLFRAM_' . a:key . '_END__')
    return l:start >= 0 && l:end > l:start ? a:output[l:start + 1 : l:end - 1] : []
endfunction

function! s:StartWolframJob(command, output, Callback) abort
    if empty(a:command)
        return v:null
    endif
    if has('nvim')
        " The output can be large. Stream it to disk, with argv passed literally.
        let l:job = jobstart(['sh', '-c', 'exec "$@" > "$0" 2>/dev/null', a:output] + a:command, {
            \ 'stdin': 'null', 'on_exit': {job, status, event -> call(a:Callback, [job, status])},
            \ })
        return l:job > 0 ? l:job : v:null
    endif
    if !has('job')
        return v:null
    endif
    let l:job = job_start(a:command, {
        \ 'in_io': 'null', 'err_io': 'null', 'out_io': 'file', 'out_name': a:output,
        \ 'exit_cb': a:Callback,
        \ })
    return job_status(l:job) ==# 'fail' ? v:null : l:job
endfunction

function! s:StartWolframQuery(command, Callback) abort
    let l:output = tempname()
    let l:job = s:StartWolframJob(a:command, l:output, function(a:Callback, [l:output]))
    if l:job is v:null
        call delete(l:output)
    endif
    return l:job
endfunction

function! s:WriteWolframCacheFile(file, lines) abort
    let l:temporary = a:file . '.' . getpid() . '.tmp'
    try
        call mkdir(fnamemodify(a:file, ':h'), 'p')
        if writefile(a:lines, l:temporary) != 0 || rename(l:temporary, a:file) != 0
            throw 'could not write ' . a:file
        endif
    finally
        if filereadable(l:temporary)
            call delete(l:temporary)
        endif
    endtry
endfunction

function! s:SaveWolframGetPaths(verbose, output, job, status) abort
    let s:wolfram_get_paths_job = v:null
    try
        let l:paths = a:status == 0 && filereadable(a:output)
            \ ? s:WolframQueryLines(readfile(a:output), 'PATH') : []
    finally
        call delete(a:output)
    endtry
    if empty(l:paths)
        if a:verbose
            echomsg 'Could not read Wolfram $Path for Get completion'
        endif
        return
    endif

    let s:wolfram_get_paths = l:paths
    let l:file = s:WolframCacheFile('wolfram-get-paths.txt')
    try
        call s:WriteWolframCacheFile(l:file, l:paths)
    catch
        if a:verbose
            echomsg 'Wolfram $Path refreshed in memory: ' . v:exception
        endif
        return
    endtry
    if a:verbose
        echomsg 'Refreshed Wolfram $Path for Get completion (' . len(l:paths) . ' entries)'
    endif
endfunction

function! s:RefreshWolframGetPaths(verbose) abort
    if get(s:, 'wolfram_get_paths_job', v:null) isnot v:null
        return
    endif
    let s:wolfram_get_paths_job = s:StartWolframQuery(s:WolframQueryCommand(s:WolframPathQueryCode(), 0),
        \ function('s:SaveWolframGetPaths', [a:verbose]))
    if s:wolfram_get_paths_job is v:null && a:verbose
        echomsg 'Could not start a Wolfram kernel to refresh $Path'
    endif
endfunction

function! s:WolframGetPaths() abort
    if !exists('s:wolfram_get_paths')
        " The definition-search cache is sorted and filtered. Get needs the original order.
        let l:file = s:WolframCacheFile('wolfram-get-paths.txt')
        let s:wolfram_get_paths = filereadable(l:file) ? readfile(l:file) : []
        if empty(s:wolfram_get_paths)
                    \ || getftime(expand('~/.Wolfram/Kernel/init.m')) > getftime(l:file)
            call s:RefreshWolframGetPaths(0)
        endif
    endif
    return s:wolfram_get_paths
endfunction

function! s:WolframGetPrefix() abort
    let l:before = strpart(getline('.'), 0, col('.') - 1)
    return matchstrpos(l:before,
        \ '\%(^\|[^[:alnum:]$`]\)\%(System`\)\?Get\s*\[\s*"\zs\%([^"\\]\|\\.\)*$')
endfunction

function! DotfilesWolframInGet() abort
    return s:WolframGetPrefix()[1] >= 0
endfunction

function! s:WolframAbsolutePath(path) abort
    let l:path = stridx(a:path, '~/') == 0 ? expand('~') . strpart(a:path, 1) : a:path
    return simplify(fnamemodify(l:path, ':p'))
endfunction

function! s:WolframGetRoots(parent) abort
    if a:parent =~# '^\%(/\|\~/\|\./\|\.\./\)'
        return [[s:WolframAbsolutePath(a:parent), '[path]', 1]]
    endif

    let l:cwd = s:WolframAbsolutePath(getcwd())
    let l:roots = []
    let l:seen = {}
    for l:path in s:WolframGetPaths()
        let l:root = s:WolframAbsolutePath(l:path)
        if !has_key(l:seen, l:root)
            let l:label = l:root ==# l:cwd ? '[cwd]' : '[$Path]'
            call add(l:roots, [l:root . '/' . a:parent, l:label, 1])
            let l:seen[l:root] = 1
        endif
    endfor
    if !has_key(l:seen, l:cwd)
        call add(l:roots, [l:cwd . '/' . a:parent, '[cwd]', 0])
        let l:seen[l:cwd] = 1
    endif
    let l:file_dir = s:WolframAbsolutePath(expand('%:p:h'))
    if !has_key(l:seen, l:file_dir)
        call add(l:roots, [l:file_dir . '/' . a:parent, '[buffer]', 0])
    endif
    return l:roots
endfunction

function! s:WolframGetCandidates(prefix) abort
    let l:prefix = substitute(a:prefix, '\\\(["\\]\)', '\1', 'g')
    let l:split = strridx(l:prefix, '/') + 1
    let l:parent = strpart(l:prefix, 0, l:split)
    let l:leaf = strpart(l:prefix, l:split)
    let l:spellings = {}
    let l:local = []
    let l:search_path = []
    for [l:directory, l:label, l:relative] in s:WolframGetRoots(l:parent)
        if !isdirectory(l:directory)
            continue
        endif
        try
            let l:names = readdir(l:directory, {name ->
                \ stridx(name, l:leaf) == 0 && (name !~# '^\.' || l:leaf =~# '^\.')
                \ && name !~# '[[:cntrl:]]'})
        catch /^Vim\%((\a\+)\)\=:E484:/
            continue
        endtry
        for l:name in l:names
            let l:path = l:directory . '/' . l:name
            let l:folder = isdirectory(l:path)
            if !l:folder && !filereadable(l:path)
                continue
            endif
            let l:suffix = l:folder ? '/' : ''
            let l:short = l:parent . l:name . l:suffix
            " Keep the first file on $Path relative. Later copies need explicit paths.
            let l:shadowed = has_key(l:spellings, l:short)
            if l:relative
                let l:spellings[l:short] = 1
                if l:shadowed && l:folder
                    continue
                endif
            endif
            if l:relative && !l:shadowed
                let l:word = l:short
            elseif l:label ==# '[cwd]'
                let l:word = './' . l:short
            else
                let l:word = simplify(l:path) . l:suffix
            endif
            let l:items = l:label ==# '[$Path]' ? l:search_path : l:local
            call add(l:items, {'word': escape(l:word, '\"'), 'menu': l:label})
        endfor
    endfor
    return l:local + l:search_path
endfunction

function! DotfilesWolframCompleteGet() abort
    let [l:prefix, l:start] = s:WolframGetPrefix()[0 : 1]
    if l:start >= 0
        let l:items = s:WolframGetCandidates(l:prefix)
        if !empty(l:items)
            call complete(l:start + 1, l:items)
        endif
    endif
endfunction

function! s:WolframGetTab() abort
    if !DotfilesWolframInGet()
        if exists('*DotfilesInsertTab')
            return DotfilesInsertTab()
        endif
        return maparg('<Plug>SuperTabForward', 'i') ==# '' ? "\<Tab>" : "\<Plug>SuperTabForward"
    endif
    if pumvisible() || complete_info(['mode']).mode ==# 'eval'
        return "\<C-n>"
    endif
    return "\<Cmd>call DotfilesWolframCompleteGet()\<CR>"
endfunction

augroup dotfiles_wolfram_get
    autocmd!
    if !has('nvim')
        autocmd FileType mma inoremap <silent><buffer><expr> <Tab> <SID>WolframGetTab()
    endif
augroup END

command! WolframRefreshGetPaths call s:RefreshWolframGetPaths(1)

function! s:WolframPathStartsWith(path, prefix) abort
    return stridx(a:path, a:prefix) == 0
endfunction

function! s:WolframPathRelevant(path) abort
    let l:path = fnamemodify(a:path, ':p')
    let l:home = fnamemodify($HOME, ':p')

    if l:path ==# l:home
        return 0
    endif

    for l:pattern in get(g:, 'wolfram_definition_path_exclude_patterns', [])
        if l:path =~# l:pattern
            return 0
        endif
    endfor

    return 1
endfunction

function! s:WolframPathRank(path) abort
    let l:path = fnamemodify(a:path, ':p')
    let l:dev = fnamemodify($HOME . '/dev/', ':p')
    let l:soft = fnamemodify($HOME . '/soft/', ':p')
    let l:user_apps = fnamemodify($HOME . '/.Wolfram/Applications/', ':p')
    let l:user_autoload = fnamemodify($HOME . '/.Wolfram/Autoload/', ':p')
    let l:user_kernel = fnamemodify($HOME . '/.Wolfram/Kernel/', ':p')
    let l:xdg_apps = fnamemodify($HOME . '/.local/share/Wolfram/ApplicationData/Applications/', ':p')

    if s:WolframPathStartsWith(l:path, l:dev) || s:WolframPathStartsWith(l:path, l:soft)
        return 10
    endif
    if s:WolframPathStartsWith(l:path, l:user_apps) || s:WolframPathStartsWith(l:path, l:xdg_apps)
        return 20
    endif
    if s:WolframPathStartsWith(l:path, l:user_autoload)
        return 30
    endif
    if s:WolframPathStartsWith(l:path, l:user_kernel)
        return 40
    endif
    if l:path =~# '/AddOns/\%(Applications\|Packages\|Autoload\|ExtraPackages\)/'
        return 50
    endif
    if l:path =~# '/SystemFiles/\%(Kernel/Packages\|Autoload\)/'
        return 60
    endif
    return 90
endfunction

function! s:CompareWolframPaths(left, right) abort
    let l:left_rank = s:WolframPathRank(a:left)
    let l:right_rank = s:WolframPathRank(a:right)

    if l:left_rank == l:right_rank
        return a:left ==# a:right ? 0 : (a:left <# a:right ? -1 : 1)
    endif

    return l:left_rank < l:right_rank ? -1 : 1
endfunction

function! s:CurateWolframRuntimePaths(paths) abort
    let l:curated = []

    for l:path in a:paths
        let l:expanded = fnamemodify(expand(l:path), ':p')
        if isdirectory(l:expanded) && s:WolframPathRelevant(l:expanded) && index(l:curated, l:expanded) < 0
            call add(l:curated, l:expanded)
        endif
    endfor

    call sort(l:curated, function('s:CompareWolframPaths'))
    return l:curated
endfunction

function! s:BuildWolframRgCommand(pattern, paths, color_mode) abort
    let l:cmd = 'rg --column --line-number --no-heading --smart-case --color=' . a:color_mode
        \ . ' --glob "*.{m,wl,wls,wlt,mt}" ' . shellescape(a:pattern)

    for l:path in a:paths
        let l:cmd .= ' ' . shellescape(l:path)
    endfor

    return l:cmd
endfunction

function! s:BuildWolframSymbolRgCommand(paths) abort
    let l:pattern = '^\s*([A-Za-z$`][A-Za-z0-9$`]*)(\s*::usage\s*=|\s*\[.*\]\s*(:=|=)|\s*(:=|=))'
    return ['rg', '--no-config', '--no-filename', '--no-line-number', '--color=never',
        \ '--glob', '*.{m,wl,wls,wlt,mt}', '--only-matching', '--replace', '$1',
        \ '--', l:pattern] + a:paths
endfunction

function! s:WolframAddCompletionSymbol(symbols, symbol) abort
    if empty(a:symbol)
        return
    endif

    let a:symbols[a:symbol] = 1

    if stridx(a:symbol, '`') >= 0
        let l:tail = substitute(a:symbol, '^.*`', '', '')
        if !empty(l:tail)
            let a:symbols[l:tail] = 1
        endif
    endif
endfunction

function! s:LoadWolframCompletionSymbols(lines) abort
    let l:symbols = {}

    for l:line in uniq(sort(a:lines))
        call s:WolframAddCompletionSymbol(l:symbols, trim(l:line))
    endfor

    return sort(keys(l:symbols))
endfunction

function! s:WolframSymbolsCacheKey(paths) abort
    let l:hash = 5381

    for l:char in split(join(map(copy(a:paths), 'fnamemodify(v:val, ":p")'), "\n"), '\zs')
        let l:hash = (l:hash * 33 + char2nr(l:char)) % 2147483647
    endfor

    return printf('%08x', l:hash)
endfunction

function! s:WolframRuntimePaths(allow_sync) abort
    let l:cache_file = s:WolframRuntimePathsCacheFile()

    if exists('s:wolfram_runtime_paths')
        return copy(s:wolfram_runtime_paths)
    endif

    if filereadable(l:cache_file)
        let l:paths = s:CurateWolframRuntimePaths(readfile(l:cache_file))
        let s:wolfram_runtime_paths = l:paths
        return copy(s:wolfram_runtime_paths)
    endif

    if !get(g:, 'wolfram_definition_query_runtime_path', 1)
        return []
    endif
    if !a:allow_sync
        return s:CurateWolframRuntimePaths(s:WolframGetPaths())
    endif

    let l:command = s:WolframQueryCommand(s:WolframPathQueryCode(), 0)
    if empty(l:command)
        let s:wolfram_runtime_paths = []
        return []
    endif

    let l:output = systemlist(join(map(l:command, 'shellescape(v:val)'), ' '))
    if v:shell_error != 0
        let s:wolfram_runtime_paths = []
        return []
    endif

    let l:paths = s:CurateWolframRuntimePaths(s:WolframQueryLines(l:output, 'PATH'))

    call s:WriteWolframCacheFile(l:cache_file, l:paths)
    let s:wolfram_runtime_paths = l:paths
    return copy(s:wolfram_runtime_paths)
endfunction

function! s:WolframProjectPath() abort
    let l:directory = expand('%:p:h')
    let l:root = l:directory
    while !empty(l:root)
        let l:git = l:root . '/.git'
        if isdirectory(l:git) || filereadable(l:git)
            return l:root
        endif
        let l:parent = fnamemodify(l:root, ':h')
        if l:parent ==# l:root
            break
        endif
        let l:root = l:parent
    endwhile
    return l:directory
endfunction

function! s:WolframLibraryPaths(allow_sync, project) abort
    let l:paths = []
    for l:path in s:WolframRuntimePaths(a:allow_sync)
        if index(l:paths, l:path) < 0
            call add(l:paths, l:path)
        endif
    endfor

    for l:path in get(g:, 'wolfram_definition_search_paths', [])
        let l:expanded = expand(l:path)
        if isdirectory(l:expanded) && index(l:paths, l:expanded) < 0
            call add(l:paths, l:expanded)
        endif
    endfor

    if !empty(a:project)
        let l:project = fnamemodify(a:project, ':p')
        call filter(l:paths, 'fnamemodify(v:val, ":p") !=# l:project')
    endif
    return l:paths
endfunction

function! s:WolframSearchPaths(allow_sync) abort
    let l:project = s:WolframProjectPath()
    let l:paths = s:WolframLibraryPaths(a:allow_sync, l:project)
    return empty(l:project) ? l:paths : [l:project] + l:paths
endfunction

let s:wolfram_completion_symbols = {}
let s:wolfram_symbol_jobs = {}

function! s:SaveWolframSymbolScan(key, cache, output, verbose, job, status) abort
    try
        if get(s:wolfram_symbol_jobs, a:key, v:null) isnot a:job
            return
        endif
        call remove(s:wolfram_symbol_jobs, a:key)
        if index([0, 1], a:status) < 0
            let s:wolfram_completion_symbols[a:key] = []
            if a:verbose
                echomsg 'Wolfram symbol scan failed (rg exit ' . a:status . ')'
            endif
            return
        endif
        let l:symbols = s:LoadWolframCompletionSymbols(readfile(a:output))
        let s:wolfram_completion_symbols[a:key] = l:symbols
        call s:WriteWolframCacheFile(a:cache, l:symbols)
        if a:verbose
            echomsg 'Refreshed Wolfram symbol cache (' . len(l:symbols) . ' entries)'
        endif
    catch
        if a:verbose
            echomsg 'Could not refresh the Wolfram symbol cache: ' . v:exception
        endif
    finally
        call delete(a:output)
    endtry
endfunction

function! s:WolframCompletionSymbols(paths, verbose) abort
    if empty(a:paths)
        return []
    endif
    let l:cache_key = s:WolframSymbolsCacheKey(a:paths)
    if has_key(s:wolfram_completion_symbols, l:cache_key)
        return s:wolfram_completion_symbols[l:cache_key]
    endif

    let l:cache_file = s:WolframCacheFile('wolfram-symbols-' . l:cache_key . '.txt')
    if filereadable(l:cache_file)
        " The cache writer already sorts, deduplicates, and adds unqualified names.
        let s:wolfram_completion_symbols[l:cache_key] = readfile(l:cache_file)
        return s:wolfram_completion_symbols[l:cache_key]
    endif

    if has_key(s:wolfram_symbol_jobs, l:cache_key)
        return []
    endif
    if !executable('rg')
        if a:verbose
            echomsg 'Wolfram symbol completion needs ripgrep to build the cache'
        endif
        return []
    endif
    let l:output = tempname()
    let l:job = s:StartWolframJob(s:BuildWolframSymbolRgCommand(a:paths), l:output,
        \ function('s:SaveWolframSymbolScan', [l:cache_key, l:cache_file, l:output, a:verbose]))
    if l:job is v:null
        call delete(l:output)
        if a:verbose
            echomsg 'Could not start ripgrep for Wolfram symbol completion'
        endif
    else
        let s:wolfram_symbol_jobs[l:cache_key] = l:job
    endif
    return []
endfunction

function! s:ClearWolframCompletionSymbols() abort
    let l:jobs = values(s:wolfram_symbol_jobs)
    let s:wolfram_symbol_jobs = {}
    let s:wolfram_completion_symbols = {}
    for l:job in l:jobs
        if has('nvim')
            call jobstop(l:job)
        else
            call job_stop(l:job)
        endif
    endfor
    for l:cache_file in glob(s:WolframCacheFile('wolfram-symbols-*.txt'), 0, 1)
        call delete(l:cache_file)
    endfor
endfunction

let s:wolfram_system_symbols_job = v:null

function! s:SaveWolframSystemSymbols(cache, verbose, output, job, status) abort
    let s:wolfram_system_symbols_job = v:null
    try
        let l:names = a:status == 0 ? s:WolframQueryLines(readfile(a:output), 'SYSTEM_SYMBOLS') : []
        if index(l:names, 'Integrate') < 0
            throw 'the kernel did not return a system symbol list'
        endif
        let s:wolfram_system_symbols = uniq(sort(l:names))
        call s:WriteWolframCacheFile(a:cache, s:wolfram_system_symbols)
        if a:verbose
            echomsg 'Refreshed Wolfram system symbol cache (' . len(s:wolfram_system_symbols) . ' entries)'
        endif
    catch
        if a:verbose
            echomsg 'Could not refresh Wolfram system symbols: ' . v:exception
        endif
    finally
        call delete(a:output)
    endtry
endfunction

function! s:RefreshWolframSystemSymbols(verbose) abort
    if s:wolfram_system_symbols_job isnot v:null
        return
    endif
    let l:code = join([
        \ 'WriteString[First[$Output], "__WOLFRAM_SYSTEM_SYMBOLS_BEGIN__\n"]',
        \ 'WriteString[First[$Output], StringRiffle[StringReplace[Names["System`*"], StartOfString ~~ "System`" -> ""], "\n"], "\n"]',
        \ 'WriteString[First[$Output], "__WOLFRAM_SYSTEM_SYMBOLS_END__\n"]',
        \ 'Quit[]',
        \ ], '; ')
    let l:cache = s:WolframCacheFile('wolfram-system-symbols.txt')
    let s:wolfram_system_symbols_job = s:StartWolframQuery(s:WolframQueryCommand(l:code, 1),
        \ function('s:SaveWolframSystemSymbols', [l:cache, a:verbose]))
    if s:wolfram_system_symbols_job is v:null && a:verbose
        echomsg 'Could not start a Wolfram kernel to refresh system symbols'
    endif
endfunction

function! s:WolframSystemSymbols() abort
    if !exists('s:wolfram_system_symbols')
        let l:cache = s:WolframCacheFile('wolfram-system-symbols.txt')
        let s:wolfram_system_symbols = filereadable(l:cache) ? readfile(l:cache) : []
        if empty(s:wolfram_system_symbols)
            call s:RefreshWolframSystemSymbols(0)
        endif
    endif
    return s:wolfram_system_symbols
endfunction

function! s:WolframRefreshCompletionSymbols() abort
    call s:ClearWolframCompletionSymbols()
    call s:WolframCompletionSymbols(s:WolframCompletionPaths('project'), 1)
    call s:WolframCompletionSymbols(s:WolframCompletionPaths('library'), 1)
    call s:RefreshWolframSystemSymbols(1)
endfunction

function! s:WolframPrefixSymbols(symbols, prefix) abort
    let l:first = 0
    let l:end = len(a:symbols)
    while l:first < l:end
        let l:mid = (l:first + l:end) / 2
        if a:symbols[l:mid] <# a:prefix
            let l:first = l:mid + 1
        else
            let l:end = l:mid
        endif
    endwhile
    let l:end = l:first
    while l:end < len(a:symbols) && stridx(a:symbols[l:end], a:prefix) == 0
        let l:end += 1
    endwhile
    let l:matches = l:end > l:first ? a:symbols[l:first : l:end - 1] : []
    " Vim's stable sort keeps the index's alphabetical order for equal lengths.
    return sort(l:matches, {left, right -> strchars(left) - strchars(right)})
endfunction

function! s:WolframCompletionPaths(scope) abort
    let l:project = s:WolframProjectPath()
    if a:scope ==# 'project'
        return empty(l:project) ? [] : [l:project]
    endif
    return s:WolframLibraryPaths(0, l:project)
endfunction

function! s:WolframBufferSymbols(prefix, ctx) abort
    let l:pattern = '\C\%([[:alnum:]$`]\)\@<!\%([[:alpha:]$`]\)\@='
        \ . '\%([[:alpha:]$`][[:alnum:]$`]*`\|`\)\?'
        \ . escape(a:prefix, '$') . '[[:alnum:]$`]*'
    if exists('*matchbufline')
        " Narrow the buffer with a literal search before extracting symbols.
        let l:matches = matchbufline(bufnr(), '\C\V' . a:prefix, 1, '$')
        let l:lines = uniq(map(l:matches, 'v:val.lnum'))
    else
        let l:lines = range(1, line('$'))
    endif

    let l:cursor = a:ctx.col - 1
    let l:names = {}
    for l:lnum in l:lines
        let l:text = getline(l:lnum)
        let l:end = 0
        while 1
            let [l:name, l:start, l:end] = matchstrpos(l:text, l:pattern, l:end)
            if l:start < 0
                break
            endif
            if has_key(l:names, l:name) || (l:lnum == a:ctx.lnum && l:start < l:cursor && l:end >= l:cursor)
                continue
            endif
            if &l:syntax ==# 'mma' && !empty(filter(synstack(l:lnum, l:start + 1), {_, id ->
                \ synIDattr(id, 'name') =~# '^mma\%(Comment\|FunctionComment\|FunctionTitle\|String\|Unicode\)'}))
                continue
            endif
            let l:names[l:name] = 1
        endwhile
    endfor
    return s:WolframPrefixSymbols(s:LoadWolframCompletionSymbols(keys(l:names)), a:prefix)
endfunction

function! DotfilesWolframSymbolMatches(scope, kw, ctx) abort
    let l:kw = a:kw
    if a:scope ==# 'buffer'
        let l:matches = map(s:WolframBufferSymbols(l:kw, a:ctx), '{"word": v:val, "menu": "[file]"}')
    else
        let l:label = a:scope ==# 'project' ? '[project]' : '[wolfram]'
        let l:symbols = s:WolframCompletionSymbols(s:WolframCompletionPaths(a:scope), 0)
        let l:matches = map(s:WolframPrefixSymbols(l:symbols, l:kw), '{"word": v:val, "menu": l:label}')
    endif
    if a:scope ==# 'library'
        let l:qualifier = stridx(l:kw, 'System`') == 0 ? 'System`' : ''
        if stridx(l:kw, '`') < 0 || !empty(l:qualifier)
            let l:system = s:WolframPrefixSymbols(s:WolframSystemSymbols(), strpart(l:kw, len(l:qualifier)))
            let l:matches = map(l:system, '{"word": l:qualifier . v:val, "menu": "[System`]"}') + l:matches
        endif
    endif
    return l:matches
endfunction

function! s:WolframAsyncompleteCompletor(scope, opt, ctx) abort
    let l:kw = matchstr(a:ctx.typed, '[$[:alnum:]`]\+$')
    if strlen(l:kw) >= get(a:opt, 'min_chars', 0)
        let l:matches = DotfilesWolframSymbolMatches(a:scope, l:kw, a:ctx)
        call asyncomplete#complete(a:opt.name, a:ctx, a:ctx.col - strlen(l:kw), l:matches)
    endif
endfunction

function! s:WolframRgLineToLocation(line) abort
    let l:clean = substitute(a:line, '\e\[[0-9;]*m', '', 'g')
    let l:match = matchlist(l:clean, '^\(.\{-}\):\(\d\+\):\(\d\+\):')

    if empty(l:match)
        return {}
    endif

    return {
        \ 'filename': l:match[1],
        \ 'lnum': str2nr(l:match[2]),
        \ 'col': str2nr(l:match[3]),
        \ }
endfunction

function! s:OpenWolframLocation(location) abort
    if empty(a:location)
        return
    endif

    execute 'edit ' . fnameescape(a:location.filename)
    execute a:location.lnum
    call cursor(a:location.lnum, a:location.col)
    normal! zvzz
endfunction

function! s:WolframDefinitionSink(lines) abort
    if empty(a:lines)
        return
    endif

    call s:OpenWolframLocation(s:WolframRgLineToLocation(a:lines[0]))
endfunction

function! s:WolframDefinitionSpec(command) abort
    return fzf#vim#with_preview({
        \ 'source': a:command,
        \ 'sink*': function('s:WolframDefinitionSink'),
        \ 'options': [
        \   '--ansi',
        \   '--prompt', 'WolframDef> ',
        \   '--delimiter', ':',
        \   '--select-1',
        \   '--exit-0',
        \ ],
        \ })
endfunction

function! s:WolframRefreshPaths() abort
    let l:cache_file = s:WolframRuntimePathsCacheFile()

    unlet! s:wolfram_runtime_paths
    if filereadable(l:cache_file)
        call delete(l:cache_file)
    endif
    call s:ClearWolframCompletionSymbols()

    let l:paths = s:WolframRuntimePaths(1)
    echo 'Refreshed Wolfram $Path cache (' . len(l:paths) . ' entries) and cleared symbol cache'
endfunction

function! s:WolframGotoDefinition() abort
    let l:symbol = expand('<cword>')
    let l:paths = s:WolframSearchPaths(1)
    let l:symbol_pattern = ''
    let l:pattern = ''
    let l:cmd = ''

    if empty(l:symbol)
        echoerr 'No Wolfram symbol under cursor'
        return
    endif

    if empty(l:paths)
        echoerr 'No Wolfram definition search paths are configured'
        return
    endif

    let l:symbol_pattern = escape(l:symbol, '\.^$~[]*+?()|{}')
    let l:pattern = '^\s*' . l:symbol_pattern . '(\s*::usage\s*=|\s*\[.*\]\s*(:=|=)|\s*(:=|=))'

    if exists('g:loaded_fzf') && exists('g:loaded_fzf_vim')
        let l:cmd = s:BuildWolframRgCommand(l:pattern, l:paths, 'always')
        call fzf#run(fzf#wrap('wolfram-definitions', s:WolframDefinitionSpec(l:cmd)))
        return
    endif

    let l:cmd = s:BuildWolframRgCommand(l:pattern, l:paths, 'never')
    let l:matches = systemlist(l:cmd)

    if v:shell_error != 0 || empty(l:matches)
        echo 'No Wolfram definition found for ' . l:symbol
        return
    endif

    call setqflist([], 'r', {
        \ 'title': 'Wolfram definitions for ' . l:symbol,
        \ 'lines': l:matches,
        \ 'efm': '%f:%l:%c:%m',
        \ })

    if len(l:matches) == 1
        cfirst
    else
        copen
    endif
endfunction

function! DotfilesWolframRegisterAsyncompleteSource() abort
    for [l:name, l:scope, l:priority] in [
        \ ['wolfram_file', 'buffer', 300], ['wolfram_project', 'project', 200], ['wolfram', 'library', 50]]
        call asyncomplete#register_source({
            \ 'name': l:name,
            \ 'allowlist': ['mma'],
            \ 'completor': function('s:WolframAsyncompleteCompletor', [l:scope]),
            \ 'min_chars': 2,
            \ 'priority': l:priority,
            \ 'refresh_pattern': '[$[:alnum:]`]\+$',
            \ })
    endfor
endfunction

command! WolframGotoDefinition call s:WolframGotoDefinition()
command! WolframRefreshPaths call s:WolframRefreshPaths()
command! WolframRefreshSymbols call s:WolframRefreshCompletionSymbols()
