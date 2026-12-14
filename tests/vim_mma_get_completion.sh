#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
vim_bin=$(command -v "${VIM_BIN:-vim}")

mkdir -p "$tmp_dir"/{bin,work/ai/getres,buffer/ai/getres,library/ai/getres,home}
touch "$tmp_dir/buffer/test.m" "$tmp_dir/buffer/ai/getres/buffer.m" \
    "$tmp_dir/work/ai/getres/shared.m" "$tmp_dir/work/ai/getres/café \"quoted\".m" \
    "$tmp_dir/library/ai/getres/shared.m" "$tmp_dir/library/ai/getres/package.m"

cat > "$tmp_dir/bin/WolframKernel" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
printf 'query\n' >> "$MMA_TEST_DIR/queries"
for ((attempt = 0; attempt < 100; attempt++)); do
    if [[ -f "$MMA_TEST_DIR/kernel-ready" ]]; then
        printf '%s\n' '__WOLFRAM_PATH_BEGIN__' "$MMA_TEST_DIR/library" '.' '__WOLFRAM_PATH_END__'
        exit
    fi
    sleep 0.02
done
exit 1
EOF
chmod 0755 "$tmp_dir/bin/WolframKernel"

cat > "$tmp_dir/probe.vim" <<'EOF'
set encoding=utf-8 completeopt=menuone,noselect
inoremap <Plug>SuperTabForward fallback
execute 'source ' . fnameescape($MMA_TEST_CONFIG)
execute 'cd ' . fnameescape($MMA_TEST_DIR . '/work')
execute 'edit ' . fnameescape($MMA_TEST_DIR . '/buffer/test.m')
set filetype=mma

function! GetWords(prefix, suffix) abort
    call setline(1, a:prefix . a:suffix)
    call cursor(1, strlen(a:prefix) + 1)
    let l:insert = empty(a:suffix) ? 'A' : 'i'
    call feedkeys(l:insert . "\<Tab>\<Cmd>let g:items = complete_info(['items']).items\<CR>\<C-e>\<Esc>", 'xt')
    call assert_equal(a:prefix . a:suffix, getline(1))
    return map(g:items, 'v:val.word')
endfunction

" A cold cache completes local paths while the kernel job is still waiting.
call assert_equal(['./ai/getres/', $MMA_TEST_DIR . '/buffer/ai/getres/'], GetWords('(* Get["ai/getres', ' *)'))
call assert_equal(-1, getftime($XDG_CACHE_HOME . '/vim/wolfram-get-paths.txt'))
call writefile([], $MMA_TEST_DIR . '/kernel-ready')
let cache = $XDG_CACHE_HOME . '/vim/wolfram-get-paths.txt'
for attempt in range(50)
    if filereadable(cache)
        break
    endif
    sleep 20m
endfor
call assert_equal([$MMA_TEST_DIR . '/library', '.'], readfile(cache))

" Files on a later root need an explicit path when the name is shared.
let words = GetWords('(* Get["ai/getres/', ' *)')
call assert_equal(['ai/getres/café \"quoted\".m', './ai/getres/shared.m',
    \ $MMA_TEST_DIR . '/buffer/ai/getres/buffer.m', 'ai/getres/package.m', 'ai/getres/shared.m'], words)
call assert_equal(['./ai/getres/shared.m'], GetWords('Get["./ai/getres/sh', ''))
call assert_equal(['../library/ai/getres/shared.m'], GetWords('Get["../library/ai/getres/sh', ''))
call assert_equal(['ai/getres/café \"quoted\".m'], GetWords('System`Get [ "ai/getres/café \"', ''))
call assert_true(index(GetWords('Get["', ''), 'ai/') >= 0)
call assert_equal(['query'], readfile($MMA_TEST_DIR . '/queries'))

call setline(1, '(* Get["ai/getres/pack *)')
call cursor(1, strlen('(* Get["ai/getres/pack') + 1)
call feedkeys("i\<Tab>\<Tab>\<C-y>\<Esc>", 'xt')
call assert_equal('(* Get["ai/getres/package.m *)', getline(1))

call setline(1, 'OtherGet["')
call feedkeys("A\<Tab>\<Esc>", 'xt')
call assert_equal('OtherGet["fallback', getline(1))

if !empty(v:errors)
    call writefile(v:errors, $MMA_TEST_DIR . '/errors')
    cquit 1
endif
qa!
EOF

if ! PATH="$tmp_dir/bin:$PATH" HOME="$tmp_dir/home" XDG_CACHE_HOME="$tmp_dir/cache" \
    MMA_TEST_DIR="$tmp_dir" MMA_TEST_CONFIG="$repo_dir/vim/config/wolfram.vim" \
    "$vim_bin" -Nu NONE -n -i NONE -X -es -V1"$tmp_dir/vim.log" -S "$tmp_dir/probe.vim" \
    > "$tmp_dir/output" 2>&1; then
    if [[ -f "$tmp_dir/errors" ]]; then cat "$tmp_dir/errors" >&2; fi
    tail -n 30 "$tmp_dir/vim.log" >&2
    exit 1
fi

printf 'Vim Mathematica Get completion checks passed\n'
