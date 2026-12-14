#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
mkdir "$tmp_dir/bin"
nvim_bin=$(command -v "${NVIM_BIN:-nvim}")
ln -s "$(command -v bash)" "$tmp_dir/bin/bash"
ln -s "$(command -v cat)" "$tmp_dir/bin/cat"

cat > "$tmp_dir/clipboard" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
printf '%s %s\n' "$DISPLAY" "${XAUTHORITY-}" >> "$FIXTURE/tools"
[[ "$DISPLAY" == :working && "${XAUTHORITY-}" == good ]] || exit 1
case "$1" in
    --input) cat > "$FIXTURE/$2" ;;
    --output) cat "$FIXTURE/$2" ;;
    -i) [[ "$2" == -selection ]]; cat > "$FIXTURE/--$3" ;;
    -o) [[ "$2" == -selection ]]; cat "$FIXTURE/--$3" ;;
esac
EOF
cat > "$tmp_dir/bin/tmux" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
printf '%s\n' "$2" >> "$FIXTURE/tmux"
cat "$FIXTURE/$2"
EOF
chmod 0755 "$tmp_dir/clipboard" "$tmp_dir/bin/tmux"

cat > "$tmp_dir/check.vim" <<'EOF'
execute 'source ' . fnameescape($CLIPBOARD_CONFIG)
set clipboard=unnamedplus
call assert_equal('Forwarded X11', provider#clipboard#Executable())
call assert_false(filereadable($FIXTURE . '/tools'))

call setreg('+', ['alpha λ', 'beta'], 'V')
call assert_equal([':stale bad', ':working good'], readfile($FIXTURE . '/tools'))
call assert_equal(['DISPLAY', 'XAUTHORITY'], readfile($FIXTURE . '/tmux'))
call assert_equal(['alpha λ', 'beta'], getreg('+', 1, 1))
call assert_equal('V', getregtype('+'))

let $XAUTHORITY = 'bad again'
call assert_equal(['alpha λ', 'beta'], getreg('+', 1, 1))
call assert_equal('good', $XAUTHORITY)
call assert_equal(['DISPLAY', 'XAUTHORITY', 'DISPLAY', 'XAUTHORITY'], readfile($FIXTURE . '/tmux'))

call writefile(['unrelated'], $FIXTURE . '/DISPLAY')
call setreg('*', ['abc', 'def'], "\<C-v>3")
call assert_equal("\<C-v>3", getregtype('*'))
call assert_equal(['DISPLAY', 'XAUTHORITY', 'DISPLAY', 'XAUTHORITY'], readfile($FIXTURE . '/tmux'))

if !empty(v:errors)
    for error in v:errors | echomsg error | endfor
    cquit
endif
qa!
EOF

for tool in xsel xclip; do
    fixture="$tmp_dir/$tool"
    mkdir -p "$fixture"
    ln -s "$tmp_dir/clipboard" "$tmp_dir/bin/$tool"
    printf 'DISPLAY=:working\n' > "$fixture/DISPLAY"
    printf 'XAUTHORITY=good\n' > "$fixture/XAUTHORITY"
    env PATH="$tmp_dir/bin" DISPLAY=:stale XAUTHORITY=bad SSH_CONNECTION=fixture TMUX=fixture \
        FIXTURE="$fixture" CLIPBOARD_CONFIG="$repo_dir/vim/config/clipboard.vim" \
        NVIM_LOG_FILE="$tmp_dir/nvim.log" XDG_RUNTIME_DIR="$tmp_dir" \
        "$nvim_bin" --headless -u NONE -i NONE -n -S "$tmp_dir/check.vim"
    unlink "$tmp_dir/bin/$tool"
done
printf 'Neovim forwarded X11 clipboard checks passed\n'
