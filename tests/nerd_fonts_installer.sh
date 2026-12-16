#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

export HOME="$tmp_dir/home with spaces" NERD_FONT_VERSION=9.8.7
export XDG_DATA_HOME="$HOME/data" XDG_CACHE_HOME="$HOME/cache" XDG_STATE_HOME="$HOME/state"
export BIN_DIR="$HOME/bin" CARGO_HOME="$HOME/cargo" NERD_FONT_TEST_ROOT="$tmp_dir"
export PATH="$tmp_dir/fake-bin:$PATH"
font=SymbolsNerdFontMono-Regular.ttf
target="$XDG_DATA_HOME/fonts/nerd-fonts/$font"
cached_font="$XDG_CACHE_HOME/bootstrap/downloads/nerd-fonts-$NERD_FONT_VERSION/$font"
mkdir -p "$tmp_dir/fake-bin"
printf 'verified font fixture\n' > "$tmp_dir/fixture"
checksum=$(sha256sum "$tmp_dir/fixture")
export NERD_FONT_SHA256=${checksum%% *}
cat > "$tmp_dir/fake-bin/curl" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ $1 == -fsSL && $3 == -o ]]
printf '%s\n' "$2" >> "$NERD_FONT_TEST_ROOT/downloads"
if [[ ${NERD_FONT_TEST_BAD_PAYLOAD:-0} == 1 ]]; then
    printf 'unexpected download\n' > "$4"
else
    cp "$NERD_FONT_TEST_ROOT/fixture" "$4"
fi
EOF
cat > "$tmp_dir/fake-bin/fc-cache" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ $# == 2 && $1 == -f && -f "$2/SymbolsNerdFontMono-Regular.ttf" ]]
printf '%s\n' "$2" >> "$NERD_FONT_TEST_ROOT/font-cache"
EOF
cat > "$tmp_dir/fake-bin/sudo" <<'EOF'
#!/usr/bin/env bash
exit 99
EOF
chmod +x "$tmp_dir/fake-bin/"*

run_installer() {
    "$repo_dir/bootstrap.sh" server --only nerd-fonts --yes
}

run_installer > "$tmp_dir/install.out"
cmp -s "$target" "$tmp_dir/fixture" || fail 'font missing from XDG_DATA_HOME'
[[ $(stat -c '%a' "$target") == 644 ]] || fail 'font installed with incorrect permissions'
cmp -s "$target" "$cached_font" || fail 'verified download was not cached'
grep -qxF "https://raw.githubusercontent.com/ryanoasis/nerd-fonts/v$NERD_FONT_VERSION/patched-fonts/NerdFontsSymbolsOnly/$font" \
    "$tmp_dir/downloads" || fail 'font installer selected the wrong release asset'
grep -qxF "${target%/*}" "$tmp_dir/font-cache" || fail 'Fontconfig cache was not refreshed'
grep -qx 'completed_components=nerd-fonts' "$XDG_STATE_HOME/bootstrap/last-run"

run_installer >> "$tmp_dir/install.out"
mv -- "$target" "$tmp_dir/linked-font"
ln -s "$tmp_dir/linked-font" "$target"
run_installer >> "$tmp_dir/install.out"
[[ ! -L "$target" ]] && cmp -s "$target" "$tmp_dir/linked-font" || fail 'cached reinstall did not replace the link safely'
[[ $(wc -l < "$tmp_dir/downloads") == 1 ]] || fail 'reruns redownloaded the font'

printf 'existing local font\n' > "$target"
printf 'incomplete download\n' > "$cached_font"
if NERD_FONT_TEST_BAD_PAYLOAD=1 run_installer > "$tmp_dir/checksum.out" 2>&1; then
    fail 'installer accepted a font with the wrong checksum'
fi
grep -qxF 'existing local font' "$target" || fail 'failed download overwrote the current font'
grep -qx 'failed_component=nerd-fonts' "$XDG_STATE_HOME/bootstrap/last-run"
run_installer >> "$tmp_dir/install.out"
cmp -s "$target" "$tmp_dir/fixture" || fail 'rerun did not recover from a corrupt download'
printf 'Nerd Font installer checks passed\n'
