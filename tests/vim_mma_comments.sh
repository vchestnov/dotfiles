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
set autoindent expandtab textwidth=79 joinspaces
setfiletype mma

let original = [
    \ 'before[]',
    \ '(* The request includes q=-1 for the correction row. Here B=I+2Q_z',
    \ '   and C=J-2B/delta. Each layout indexes the same coefficient value list. *)',
    \ 'after[]']
call setline(1, original)
call cursor(2, match(getline(2), 'Here') + 1)
execute "normal! i\<CR>\<Esc>"
let split = getline(1, '$')
call assert_equal([original[0],
    \ '(* The request includes q=-1 for the correction row. ',
    \ ' * Here B=I+2Q_z', original[2], original[3]], split)

let &l:undolevels = &l:undolevels
call cursor(2, 1)
normal! Vjjgq
let formatted = [original[0], '(*',
    \ ' * The request includes q=-1 for the correction row. Here B=I+2Q_z and',
    \ ' * C=J-2B/delta. Each layout indexes the same coefficient value list.',
    \ ' *)', original[3]]
call assert_equal(formatted, getline(1, '$'))
call assert_equal(1, &joinspaces)
undo
call assert_equal(split, getline(1, '$'), 'comment formatting undoes as one change')

silent %delete _
call setline(1, ['    (* Text.', '     * Alpha[beta. Next is another test.', '     *)'])
call cursor(2, match(getline(2), 'Next') + 1)
execute "normal! i\<CR>\<Esc>"
call assert_equal(['    (* Text.', '     * Alpha[beta. ', '     * Next is another test.', '     *)'], getline(1, '$'))

silent %delete _
setlocal textwidth=27
call setline(1, ['    (* Alpha beta gamma delta epsilon.', '', '       Another paragraph.', '    *)', 'after[]'])
call cursor(1, 1)
normal! 4gq_
call assert_equal(['    (*', '     * Alpha beta gamma', '     * delta epsilon.', '     *',
    \ '     * Another paragraph.', '     *)', 'after[]'], getline(1, '$'))

for block in [
    \ ['(* ::Section::Initialization:: *)'],
    \ ['(** This is function documentation. **)'],
    \ ['(* Outer comment.', '   (* nested comment *)', '   More text. *)'],
    \ ['source = "', '(* This is literal string data. *)', '";']]
    enew!
    setfiletype mma
    call setline(1, block)
    if block[0] =~# '^source'
        normal! 2Ggqq
    else
        execute 'normal! gg' . len(block) . 'gq_'
    endif
    call assert_equal(block, getline(1, '$'))
endfor

silent %delete _
setlocal textwidth=27
call setline(1, 'Some very long ordinary text suited for default formatting.')
normal! gqq
call assert_equal(['Some very long ordinary', 'text suited for default', 'formatting.'], getline(1, '$'))

enew!
setfiletype mma
call setline(1, [
    \ '(*',
    \ ' * The request includes q=-1 for the correction row. Here `B = I +2 Q_z` and `C',
    \ ' * = J - 2 B / delta`. Each layout indexes the same coefficient value list.',
    \ ' *)',
    \ 'Global`symbol = "`string text`";',
    \ '(* a stray `backtick *)',
    \ '(* prose (* nested `code` *) prose *)',
    \ '(** Function docs `example[]`. *)'])

function! CheckCommentSyntax(lnum, text, group) abort
    let l:column = stridx(getline(a:lnum), a:text) + 1
    call assert_equal(a:group, synIDattr(synID(a:lnum, l:column, 1), 'name'), a:text)
endfunction

call CheckCommentSyntax(2, 'request', 'mmaComment')
call CheckCommentSyntax(2, 'B =', 'mmaCommentCode')
call CheckCommentSyntax(2, 'and', 'mmaComment')
call CheckCommentSyntax(2, '`C', 'mmaCommentCode')
call CheckCommentSyntax(3, '*', 'mmaCommentCodeLeader')
call CheckCommentSyntax(3, '= J', 'mmaCommentCode')
call CheckCommentSyntax(3, 'Each', 'mmaComment')
call CheckCommentSyntax(4, '*)', 'mmaComment')
call CheckCommentSyntax(5, 'Global`', 'mmaVariable')
call CheckCommentSyntax(5, 'string text', 'mmaString')
call CheckCommentSyntax(6, 'backtick', 'mmaComment')
call CheckCommentSyntax(7, 'code', 'mmaCommentCode')
call CheckCommentSyntax(8, 'example[]', 'mmaCommentCode')
call assert_equal(synIDtrans(hlID('SpecialComment')), synIDtrans(hlID('mmaCommentCode')))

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

printf 'Vim Mathematica comment checks passed\n'
