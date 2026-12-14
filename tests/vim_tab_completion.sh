#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
vim_bin=$(command -v "${VIM_BIN:-vim}")
mkdir -p "$tmp_dir"/{autoload,paths}
touch "$tmp_dir/paths/example.m"
printf 'RightFromOtherBuffer\n' > "$tmp_dir/other.m"

cat > "$tmp_dir/autoload/asyncomplete.vim" <<'EOF'
function! asyncomplete#context() abort
    return {'typed': strpart(getline('.'), 0, col('.') - 1), 'lnum': line('.'), 'col': col('.')}
endfunction

function! asyncomplete#get_source_info(name) abort
    return {'priority': get({'file': 300, 'project': 200, 'server': 100}, a:name, 50)}
endfunction

function! asyncomplete#preprocess_complete(ctx, items) abort
    call complete(a:ctx.startcol, a:items)
endfunction

function! asyncomplete#test_refresh() abort
    let l:ctx = asyncomplete#context()
    let l:start = l:ctx.col - strlen(matchstr(l:ctx.typed, '[[:alnum:]`]\+$'))
    if l:ctx.typed ==# 'Rank'
        call call(g:asyncomplete_preprocessor[0], [l:ctx, {
            \ 'file': {'items': [{'word': 'RankCurrent', 'menu': '[file]'}], 'startcol': l:start},
            \ 'project': {'items': [{'word': 'RankProject', 'menu': '[project]'}], 'startcol': l:start},
            \ 'server': {'items': [{'word': 'RankServer', 'user_data': 'server'},
            \     {'word': 'RankCurrent', 'user_data': 'current edit'}], 'startcol': l:start},
            \ }])
        return
    endif
    let l:stem = l:ctx.typed =~# 'System`' ? 'System`' : ''
    let l:words = [{'word': l:stem . 'RightComposition'}, {'word': l:stem . 'RightFromSource'}]
    call call(g:asyncomplete_preprocessor[0], [l:ctx, {
        \ 'system': {'items': l:words, 'startcol': l:start},
        \ 'server': {'items': [{'word': l:stem . 'RightComposition', 'user_data': 'server'}], 'startcol': l:start},
        \ }])
endfunction
EOF

cat > "$tmp_dir/probe.vim" <<'EOF'
set expandtab shiftwidth=4 softtabstop=4 completeopt=menuone,noselect
execute 'set runtimepath^=' . fnameescape($VIM_TAB_FIXTURE)
execute 'cd ' . fnameescape($VIM_TAB_FIXTURE)
execute 'source ' . fnameescape($VIM_TAB_CONFIG . '/config/completion/asyncomplete.vim')
execute 'source ' . fnameescape($VIM_TAB_CONFIG . '/after/plugin/dotfiles-completion.vim')
inoremap <Plug>(asyncomplete_force_refresh) <Cmd>call asyncomplete#test_refresh()<CR>
edit current.m
badd other.m
call setline(1, 'RightFromCurrentBuffer')

function! TabItems(prefix) abort
    call setline(2, a:prefix)
    call cursor(2, 1)
    call feedkeys("A\<Tab>\<Cmd>let g:items = complete_info(['items']).items\<CR>\<Esc>", 'xt')
    return map(copy(g:items), 'v:val.word')
endfunction

call assert_equal(['RightFromCurrentBuffer', 'RightFromOtherBuffer'], TabItems('Right'))
let b:asyncomplete_enable = 1
let b:asyncomplete_active_sources = ['system', 'server']
call assert_equal(['RightComposition', 'RightFromCurrentBuffer', 'RightFromOtherBuffer', 'RightFromSource'],
    \ sort(TabItems('Right')))
let server_items = filter(copy(g:items), 'v:val.word ==# "RightComposition"')
call assert_equal(['server'], map(server_items, 'v:val.user_data'))
call assert_equal(['System`RightComposition', 'System`RightFromCurrentBuffer', 'System`RightFromOtherBuffer',
    \ 'System`RightFromSource'], sort(TabItems('System`Right')))
call setline(2, 'System`Right')
call feedkeys("A\<Tab>\<Tab>\<C-y>\<Esc>", 'xt')
call assert_equal('System`RightComposition', getline(2))

call assert_equal(['RankCurrent', 'RankProject', 'RankServer'], sort(TabItems('Rank')))
let current = filter(copy(g:items), 'v:val.word ==# "RankCurrent"')[0]
call assert_equal(['[file]', 'current edit'], [current.menu, current.user_data])
let tabs = 2
for word in ['RankCurrent', 'RankProject', 'RankServer']
    call setline(2, 'Rank')
    call cursor(2, 1)
    call feedkeys('A' . repeat("\<Tab>", tabs) . "\<Esc>", 'xt')
    call assert_equal(word, getline(2))
    let tabs += 1
endfor

call assert_equal(['./paths/example.m'], TabItems('./paths/ex'))
call assert_equal([], TabItems(''))
call assert_equal('    ', getline(2))
call assert_equal('', maparg('<C-Space>', 'i'))

if !empty(v:errors)
    call writefile(v:errors, $VIM_TAB_FIXTURE . '/errors')
    cquit 1
endif
qa!
EOF

if ! VIM_TAB_FIXTURE="$tmp_dir" VIM_TAB_CONFIG="$repo_dir/vim" \
    "$vim_bin" -Nu NONE -n -i NONE -X -es -V1"$tmp_dir/vim.log" -S "$tmp_dir/probe.vim" \
    > "$tmp_dir/output" 2>&1; then
    if [[ -f "$tmp_dir/errors" ]]; then cat "$tmp_dir/errors" >&2; fi
    tail -n 30 "$tmp_dir/vim.log" >&2
    exit 1
fi

printf 'Vim Tab completion checks passed\n'
