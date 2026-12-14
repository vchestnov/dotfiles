#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
vim_bin=$(command -v "${VIM_BIN:-vim}")

cat > "$tmp_dir/check.vim" <<'EOF'
let &runtimepath .= ',' . $MMA_TEST_RUNTIME . '/after'
filetype plugin indent on
syntax on
set autoindent expandtab

function! CheckSplit(lines, before, expected) abort
    enew!
    setfiletype mma
    call setline(1, a:lines)
    let l:last = line('$')
    call cursor(l:last, stridx(getline(l:last), a:before) + 1)
    execute "normal! i\<CR>\<Esc>"
    call assert_equal(a:expected, getline(1, '$'), string(a:lines))
endfunction

for suffix in ['', ';', ' (* note *)', ' + f[x];']
    call CheckSplit(['Print[]' . suffix], ']', ['Print[', ']' . suffix])
endfor
call CheckSplit(['Outer[', '    Print[];'], ']', ['Outer[', '    Print[', '    ];'])
call CheckSplit(['Outer[', '    Inner[]];'], ']', ['Outer[', '    Inner[', '    ]];'])
call CheckSplit(['    values[[1]];'], ']', ['    values[[1', '    ]];'])
call CheckSplit(['    Print[', '        Inner[x],', '        y];'], ']',
    \ ['    Print[', '        Inner[x],', '        y', '    ];'])
call CheckSplit(['    Print[', '        "]",', '        (* an unmatched [ *)', '        42];'], ']',
    \ ['    Print[', '        "]",', '        (* an unmatched [ *)', '        42', '    ];'])
call CheckSplit(['Print[x];'], 'x', ['Print[', '    x];'])

for preceding in [[], ['earlier = {1, 2};']]
    call CheckSplit(preceding + ['    {asdasdf, sadf, asdf}'], '}',
        \ preceding + ['    {asdasdf, sadf, asdf', '    }'])
endfor
call CheckSplit(['    {first,', '        {nested},', '        last};'], '}',
    \ ['    {first,', '        {nested},', '        last', '    };'])
call CheckSplit(['    {first,', '        "}",', '        (* an unmatched { *)', '        last};'], '}',
    \ ['    {first,', '        "}",', '        (* an unmatched { *)', '        last', '    };'])

if !empty(v:errors)
    call writefile(v:errors, $MMA_TEST_ERRORS)
    cquit 1
endif
qa!
EOF

if ! MMA_TEST_RUNTIME="$repo_dir/vim" MMA_TEST_ERRORS="$tmp_dir/errors" \
    "$vim_bin" -Nu NONE -n -i NONE -X -es -V1"$tmp_dir/vim.log" \
    -S "$tmp_dir/check.vim" > "$tmp_dir/output" 2>&1; then
    if [[ -f "$tmp_dir/errors" ]]; then cat "$tmp_dir/errors" >&2; fi
    tail -n 30 "$tmp_dir/vim.log" >&2
    exit 1
fi

printf 'Vim Mathematica indentation checks passed\n'
