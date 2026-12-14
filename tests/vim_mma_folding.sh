#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
vim_bin=$(command -v "${VIM_BIN:-vim}")

cat > "$tmp_dir/check.vim" <<'EOF'
call setline(1, ['(* ::Package:: *)', ''])
for title in ['First', 'Second', 'Third', 'Fourth', 'Fifth']
    call append('$', ['(* ::Section:: *)', '(* ' . title . ' *)', 'code[]', ''])
endfor
execute 'source ' . fnameescape($MMA_FTPLUGIN)

let sections = [3, 7, 11, 15, 19]
call assert_equal(0, foldlevel(1), 'package preamble')
call assert_equal([1, 1, 1, 1, 1], map(copy(sections), {_, n -> foldlevel(n)}))
call assert_equal(sections, map(copy(sections), {_, n -> foldclosed(n)}))
call assert_equal([6, 10, 14, 18, 22], map(copy(sections), {_, n -> foldclosedend(n)}))

enew!
call setline(1, [
            \ '(* ::Title:: *)', '(* An outline *)',
            \ '(* ::Section:: *)', '(* First section *)', 'a[]',
            \ '  (* ::Subsubsection::Closed:: *)', '(* Skipped a heading style *)', 'b[]',
            \ '(* ::Section:: *)', '(* Second section *)', 'c[]',
            \ '(* ::Chapter:: *)', '(* A chapter *)',
            \ '(* ::Section::Initialization:: *)', '(* Inside the chapter *)', 'd[]',
            \ '(* ::Subsection:: *)', '(* Inside the section *)', 'e[]',
            \ '(* ::Section:: *)', '(* Another section *)', 'f[]'])
execute 'source ' . fnameescape($MMA_FTPLUGIN)

let headings = [3, 6, 9, 12, 14, 17, 20]
call assert_equal(0, foldlevel(1), 'title stays visible')
call assert_equal([1, 2, 1, 1, 2, 3, 2], map(copy(headings), {_, n -> foldlevel(n)}))
call assert_equal([3, 3, 9, 12, 12, 12, 12], map(copy(headings), {_, n -> foldclosed(n)}))
setlocal foldlevel=1
call assert_equal([-1, 6, -1, -1, 14, 14, 20], map(copy(headings), {_, n -> foldclosed(n)}))

setlocal foldlevel=0
call cursor(3, 1)
normal! zo
call setline(5, 'a[1]')
doautocmd TextChanged
call assert_equal(-1, foldclosed(3), 'body edit preserves a manually opened fold')

" The edited heading keeps its own level but now encloses a later section.
let original_window = win_getid()
tab split
call setline(3, '(* ::Chapter:: *)')
doautocmd TextChanged
call assert_equal(2, foldlevel(9), 'promoting a heading updates later sections')
call assert_equal('2', trim(win_execute(original_window, 'echo foldlevel(9)')), 'other tabs update too')
call setline(3, '(* ::Section:: *)')
doautocmd TextChanged
call assert_equal(1, foldlevel(9), 'restoring a heading removes the extra ancestor')

if !empty(v:errors)
    call writefile(v:errors, $MMA_TEST_DIR . '/errors')
    cquit 1
endif
qa!
EOF

if ! MMA_TEST_DIR="$tmp_dir" MMA_FTPLUGIN="$repo_dir/vim/after/ftplugin/mma.vim" \
    "$vim_bin" -Nu NONE -n -i NONE -es -V1"$tmp_dir/vim.log" \
    -S "$tmp_dir/check.vim" > "$tmp_dir/output" 2>&1; then
    if [[ -f "$tmp_dir/errors" ]]; then cat "$tmp_dir/errors" >&2; fi
    tail -n 30 "$tmp_dir/vim.log" >&2
    exit 1
fi

printf 'Vim Mathematica folding checks passed\n'
