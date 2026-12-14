#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
vim_bin=$(command -v "${VIM_BIN:-vim}")
rg_bin=$(command -v rg)
mkdir -p "$tmp_dir"/{bin,autoload,project/.git,library}

cat > "$tmp_dir/bin/rg" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
printf 'scan\n' >> "$MMA_TEST_DIR/scans"
for ((attempt = 0; attempt < 100; attempt++)); do
    if [[ -f "$MMA_TEST_DIR/scan-ready" ]]; then
        exec "$MMA_TEST_RG" "$@"
    fi
    sleep 0.02
done
exit 2
EOF
chmod 0755 "$tmp_dir/bin/rg"

cat > "$tmp_dir/bin/WolframKernel" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ $1 == -noinit && ${*: -1} == *'Names["System`*"]'* ]]
printf 'query\n' >> "$MMA_TEST_DIR/queries"
for ((attempt = 0; attempt < 100; attempt++)); do
    if [[ -f "$MMA_TEST_DIR/scan-ready" ]]; then
        printf '%s\n' '__WOLFRAM_SYSTEM_SYMBOLS_BEGIN__' \
            Integrate RightComposition RightArrow RightTee '__WOLFRAM_SYSTEM_SYMBOLS_END__'
        exit
    fi
    sleep 0.02
done
exit 2
EOF
chmod 0755 "$tmp_dir/bin/WolframKernel"

cat > "$tmp_dir/project/example.m" <<'EOF'
AuditPrivate`AuditSymbol[x_] := x
AuditSupport::usage = "Test symbol.";
AuditToken = 17;
RightGCD[x_, y_] := x;
result = transform // RightComposition[RightCall, RightOther];
(* RightComment *)
label = "RightString";
EOF
printf '%s\n' 'RightFromProject[x_] := x;' 'Rightabc = 1;' 'RightZed = 1;' > "$tmp_dir/project/other.wl"
printf '%s\n' 'RightFromLibrary[x_] := x;' 'RightZ = 1;' > "$tmp_dir/library/external.wl"
cat > "$tmp_dir/autoload/asyncomplete.vim" <<'EOF'
function! asyncomplete#register_source(source) abort
    let g:sources[a:source.name] = a:source
endfunction
function! asyncomplete#complete(name, ctx, startcol, items) abort
    let g:items = a:items
endfunction
EOF
cat > "$tmp_dir/probe.vim" <<'EOF'
let g:wolfram_definition_query_runtime_path = 0
let g:wolfram_definition_search_paths = [$MMA_TEST_DIR . '/library']
execute 'set runtimepath^=' . fnameescape($MMA_TEST_DIR)
execute 'source ' . fnameescape($MMA_TEST_CONFIG)
execute 'edit ' . fnameescape($MMA_TEST_DIR . '/project/example.m')
syntax on
setlocal syntax=mma
let g:sources = {}
call DotfilesWolframRegisterAsyncompleteSource()

function! Symbols(source, prefix, ...) abort
    let g:items = []
    let l:source = g:sources[a:source]
    let l:ctx = {'typed': a:prefix, 'col': strlen(a:prefix) + 1, 'lnum': get(a:, 1, 0)}
    call call(l:source.completor, [l:source, l:ctx])
    return map(copy(g:items), 'v:val.word')
endfunction

call append('$', '$RightFromUnsaved = 1;')
call assert_equal(['$RightFromUnsaved'], Symbols('wolfram_file', '$Right'))
call assert_equal(['AuditSymbol'], Symbols('wolfram_file', 'AuditSy'))
call assert_equal(['AuditPrivate`AuditSymbol'], Symbols('wolfram_file', 'AuditPrivate`A'))
call append('$', 'Right')
call assert_equal(['RightGCD', 'RightCall', 'RightOther', 'RightComposition'],
    \ Symbols('wolfram_file', 'Right', line('$')))
call assert_equal(repeat(['[file]'], 4), map(copy(g:items), 'v:val.menu'))

if $MMA_TEST_WARM ==# '1'
    call assert_equal(['AuditSymbol', 'AuditSupport'], Symbols('wolfram_project', 'AuditS'))
else
    call assert_equal([], Symbols('wolfram_project', 'A'))
    call assert_false(filereadable($MMA_TEST_DIR . '/scans'))
    call assert_false(filereadable($MMA_TEST_DIR . '/queries'))
    call assert_equal([], Symbols('wolfram_project', 'AuditS'))
    call assert_equal([], Symbols('wolfram_project', 'AuditS'))
    call assert_equal([], Symbols('wolfram', 'Right'))
    call assert_equal([], Symbols('wolfram', 'Right'))
    call assert_equal([], glob($XDG_CACHE_HOME . '/vim/wolfram-symbols-*.txt', 0, 1))
    call writefile([], $MMA_TEST_DIR . '/scan-ready')
    for attempt in range(100)
        if len(glob($XDG_CACHE_HOME . '/vim/wolfram-symbols-*.txt', 0, 1)) == 2
                    \ && filereadable($XDG_CACHE_HOME . '/vim/wolfram-system-symbols.txt')
            break
        endif
        sleep 20m
    endfor
    call assert_equal(['AuditSymbol', 'AuditSupport'], Symbols('wolfram_project', 'AuditS'))
endif
call assert_equal(['RightGCD', 'RightZed', 'Rightabc', 'RightFromProject'],
    \ Symbols('wolfram_project', 'Right'))
call assert_equal(repeat(['[project]'], 4), map(copy(g:items), 'v:val.menu'))
call assert_equal(['RightFromProject'], Symbols('wolfram_project', 'RightFrom'))
call assert_equal(['RightTee', 'RightArrow', 'RightComposition', 'RightZ', 'RightFromLibrary'],
    \ Symbols('wolfram', 'Right'))
call assert_equal(['[System`]', '[System`]', '[System`]', '[wolfram]', '[wolfram]'],
    \ map(copy(g:items), 'v:val.menu'))
call assert_equal(['System`RightTee', 'System`RightArrow', 'System`RightComposition'],
    \ Symbols('wolfram', 'System`Right'))
call assert_equal(['scan', 'scan'], readfile($MMA_TEST_DIR . '/scans'))
call assert_equal(['query'], readfile($MMA_TEST_DIR . '/queries'))
if !empty(v:errors)
    call writefile(v:errors, $MMA_TEST_DIR . '/errors')
    cquit 1
endif
qa!
EOF

for warm in 0 1; do
    if ! PATH="$tmp_dir/bin:$PATH" XDG_CACHE_HOME="$tmp_dir/cache" \
        MMA_TEST_DIR="$tmp_dir" MMA_TEST_RG="$rg_bin" MMA_TEST_WARM="$warm" \
        MMA_TEST_CONFIG="$repo_dir/vim/config/wolfram.vim" \
        "$vim_bin" -Nu NONE -n -i NONE -X -es -V1"$tmp_dir/vim.log" -S "$tmp_dir/probe.vim" \
        > "$tmp_dir/output" 2>&1; then
        if [[ -f "$tmp_dir/errors" ]]; then cat "$tmp_dir/errors" >&2; fi
        tail -n 30 "$tmp_dir/vim.log" >&2
        exit 1
    fi
done

printf 'Vim Wolfram symbol completion checks passed\n'
