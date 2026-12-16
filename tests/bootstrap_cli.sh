#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
bootstrap="$repo_dir/bootstrap.sh"
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

run_plan() {
    local name=$1
    shift
    "$bootstrap" "$@" --dry-run > "$tmp_dir/$name.out"
}

for profile in desktop server nothing test; do
    run_plan "$profile" "$profile"
    grep -q "Profile: $profile" "$tmp_dir/$profile.out" || fail "$profile profile missing"
done

grep -q '^  dwm[[:space:]]' "$tmp_dir/test.out" || fail 'test profile must include suckless tools'

run_plan suckless-only nothing --only dwm
grep -q '^  dwm[[:space:]]' "$tmp_dir/suckless-only.out" || fail 'dwm component must be independently selectable'
grep -q '^  dwm[[:space:]]\+pinned custom source + system integration$' "$tmp_dir/suckless-only.out" \
    || fail 'suckless plan must describe maintained sources'
grep -q "Suckless sources: $HOME/soft" "$tmp_dir/suckless-only.out" \
    || fail 'suckless sources must default to ~/soft'
while read -r tool revision repo_url; do
    [[ -z "$tool" || "$tool" == \#* ]] && continue
    grep -q "^[[:space:]]*$tool[[:space:]]\+$revision$" "$tmp_dir/suckless-only.out" \
        || fail "$tool pinned commit missing from plan"
done < "$repo_dir/config/suckless.lock"
SRC_DIR="$tmp_dir/custom-sources" run_plan suckless-location nothing --only dwm
grep -q "Suckless sources: $tmp_dir/custom-sources" "$tmp_dir/suckless-location.out" \
    || fail 'suckless source location override was ignored'
printf 'dwm invalid -\n' > "$tmp_dir/invalid-suckless.lock"
if SUCKLESS_LOCK_FILE="$tmp_dir/invalid-suckless.lock" \
    "$bootstrap" nothing --only dwm --dry-run > "$tmp_dir/invalid-suckless.out" 2>&1; then
    fail 'invalid suckless commit list was accepted'
fi
grep -q 'Invalid or duplicate entry for dwm' "$tmp_dir/invalid-suckless.out" \
    || fail 'invalid suckless commit refusal was unclear'
grep -q '(no components selected)' "$tmp_dir/nothing.out" || fail 'nothing profile must be empty'

for profile in desktop server; do
    grep -q '^  leaf[[:space:]]\+pinned upstream binary$' "$tmp_dir/$profile.out" \
        || fail "$profile profile must include sudo-free Leaf"
    grep -q '^  nerd-fonts[[:space:]]\+pinned user-local font$' "$tmp_dir/$profile.out" \
        || fail "$profile profile must include sudo-free Nerd Fonts"
done

run_plan nerd-fonts-skipped server --skip nerd-fonts
if grep -q '^  nerd-fonts[[:space:]]' "$tmp_dir/nerd-fonts-skipped.out"; then
    fail 'Nerd Fonts could not be skipped on a headless server'
fi

run_plan leaf-only nothing --only leaf
grep -q '^  leaf[[:space:]]\+pinned upstream binary$' "$tmp_dir/leaf-only.out" \
    || fail 'leaf component was not independently selectable'

for profile in desktop server; do
    run_plan "graph-easy-$profile" "$profile" --only graph-easy
    grep -q '^  graph-easy[[:space:]]\+pinned CPAN tarball$' "$tmp_dir/graph-easy-$profile.out" \
        || fail 'Graph::Easy must offer a pinned tarball installer in both profiles'
    [[ $(awk '/^  [a-z]/ {count++} END {print count}' "$tmp_dir/graph-easy-$profile.out") == 1 ]] \
        || fail 'Graph::Easy must not select sudo or unrelated components'
    if grep -q '^  graph-easy[[:space:]]' "$tmp_dir/$profile.out"; then
        fail 'Graph::Easy must remain optional'
    fi
done
run_plan graph-easy-enabled server --enable graph-easy
grep -q '^  graph-easy[[:space:]]' "$tmp_dir/graph-easy-enabled.out" \
    || fail 'Graph::Easy could not be enabled alongside a profile'
run_plan graph-easy-skipped server --enable graph-easy --skip graph-easy
if grep -q '^  graph-easy[[:space:]]' "$tmp_dir/graph-easy-skipped.out"; then
    fail 'Graph::Easy could not be skipped'
fi

run_plan amflow-only nothing --only amflow
grep -q '^  amflow[[:space:]]\+tracked upstream source + C++ solver$' "$tmp_dir/amflow-only.out" \
    || fail 'AMFlow must be independently selectable with its native solver'
if grep -q '^  system-base[[:space:]]' "$tmp_dir/amflow-only.out"; then
    fail 'AMFlow must not require sudo on servers with existing dependencies'
fi
run_plan science-extra-amflow nothing --only science-extra
awk '/^  [a-z]/ {print $1}' "$tmp_dir/science-extra-amflow.out" > "$tmp_dir/science-extra-order.out"
printf '%s\n' amflow singular-interface science-extra > "$tmp_dir/science-extra-expected.out"
cmp -s "$tmp_dir/science-extra-order.out" "$tmp_dir/science-extra-expected.out" \
    || fail 'science-extra must select AMFlow and the Singular interface once before the other packages'
if "$bootstrap" nothing --only science-extra --skip amflow --dry-run > "$tmp_dir/amflow-prerequisite-error.out" 2>&1; then
    fail 'science-extra accepted an explicitly skipped AMFlow prerequisite'
fi
grep -q 'science-extra requires amflow' "$tmp_dir/amflow-prerequisite-error.out" \
    || fail 'AMFlow prerequisite refusal was unclear'

run_plan singular-interface-only server --only singular-interface
awk '/^  [a-z]/ {print $1}' "$tmp_dir/singular-interface-only.out" > "$tmp_dir/singular-interface-components.out"
printf 'singular-interface\n' > "$tmp_dir/singular-interface-expected.out"
cmp -s "$tmp_dir/singular-interface-components.out" "$tmp_dir/singular-interface-expected.out" \
    || fail 'Singular interface must be installable without rebuilding scientific software'
if "$bootstrap" nothing --only science-extra --skip singular-interface --dry-run > "$tmp_dir/interface-prerequisite-error.out" 2>&1; then
    fail 'science-extra accepted an explicitly skipped Singular interface prerequisite'
fi
grep -q 'science-extra requires singular-interface' "$tmp_dir/interface-prerequisite-error.out" \
    || fail 'Singular interface prerequisite refusal was unclear'
run_plan server-without-science server --skip science
if grep -Eq '^  (singular-interface|science-extra)[[:space:]]' "$tmp_dir/server-without-science.out"; then
    fail 'skipping science must also skip its Singular interface'
fi

run_plan pysecdec-only server --only pysecdec
awk '/^  [a-z]/ {print $1}' "$tmp_dir/pysecdec-only.out" > "$tmp_dir/pysecdec-components.out"
printf 'pysecdec\n' > "$tmp_dir/pysecdec-expected.out"
cmp -s "$tmp_dir/pysecdec-components.out" "$tmp_dir/pysecdec-expected.out" \
    || fail 'pySecDec must be selectable without unrelated components or sudo'

cli_tools=(zoxide eza dust tlrc duf procs)
for profile in desktop server; do
    for component in "${cli_tools[@]}"; do
        grep -q "^  $component[[:space:]]\+pinned source release$" "$tmp_dir/$profile.out" \
            || fail "$profile profile must include sudo-free $component"
    done
done

run_plan cli-tools-only nothing --only zoxide,eza,dust,tlrc,duf,procs
awk '/^  [a-z]/ {print $1}' "$tmp_dir/cli-tools-only.out" > "$tmp_dir/cli-tools-order.out"
printf '%s\n' go "${cli_tools[@]}" > "$tmp_dir/cli-tools-expected.out"
cmp -s "$tmp_dir/cli-tools-order.out" "$tmp_dir/cli-tools-expected.out" \
    || fail 'CLI tools must select only themselves and their Go prerequisite in provider order'

run_plan cli-tools-skip server --skip zoxide,eza,dust,tlrc,duf,procs
if grep -Eq '^  (zoxide|eza|dust|tlrc|duf|procs)[[:space:]]' "$tmp_dir/cli-tools-skip.out"; then
    fail 'CLI tools could not be skipped'
fi

run_plan duf-only nothing --only duf
grep -q '^  go[[:space:]]' "$tmp_dir/duf-only.out" || fail 'duf must select the Go toolchain'
if "$bootstrap" nothing --only duf --skip go --dry-run > "$tmp_dir/duf-prerequisite-error.out" 2>&1; then
    fail 'duf accepted an explicitly skipped Go prerequisite'
fi
grep -q 'duf requires go' "$tmp_dir/duf-prerequisite-error.out" \
    || fail 'duf missing prerequisite refusal was unclear'

# Every registry entry is independently selectable, including future additions.
"$bootstrap" --list > "$tmp_dir/components.out"
while read -r component; do
    run_plan "component-$component" nothing --only "$component"
    grep -q "^  $component[[:space:]]" "$tmp_dir/component-$component.out" \
        || fail "$component registry entry cannot be selected"
done < <(awk '/^Components / { listing=1; next } /^Groups:/ { listing=0 } listing {print $1}' "$tmp_dir/components.out")

if grep -q 'wipe-suckless' "$tmp_dir/components.out"; then fail 'removed wipe-suckless is still listed'; fi
if "$bootstrap" nothing --only wipe-suckless --dry-run > "$tmp_dir/wipe.out" 2>&1; then
    fail 'removed wipe-suckless component was accepted'
fi
grep -q 'Unknown component: wipe-suckless' "$tmp_dir/wipe.out" || fail 'removed component refusal was unclear'

run_plan science-group nothing --only science --skip julia,qd
grep -q '^  gmp[[:space:]]' "$tmp_dir/science-group.out" || fail 'science group did not expand'
if grep -Eq '^  (julia|qd)[[:space:]]' "$tmp_dir/science-group.out"; then fail 'skip did not remove group members'; fi
run_plan desktop-apps nothing --only desktop-apps
for component in krita messengers media; do
    grep -q "^  $component[[:space:]]" "$tmp_dir/desktop-apps.out" || fail 'desktop-apps group did not expand'
done

run_plan prerequisite nothing --only zettelkasten
grep -q '^  core[[:space:]]' "$tmp_dir/prerequisite.out" || fail 'required core was not selected'
if "$bootstrap" nothing --only zettelkasten --skip core --dry-run > "$tmp_dir/prerequisite-error.out" 2>&1; then
    fail 'explicitly skipped prerequisite was accepted'
fi
grep -q 'zettelkasten requires core' "$tmp_dir/prerequisite-error.out" || fail 'missing prerequisite refusal was unclear'

run_plan empty-only desktop --only=
grep -q '(no components selected)' "$tmp_dir/empty-only.out" || fail 'explicit empty --only retained profile defaults'
if "$bootstrap" nothing --only --dry-run > "$tmp_dir/missing-value.out" 2>&1; then
    fail 'missing --only value was accepted'
fi
grep -q -- '--only requires a value' "$tmp_dir/missing-value.out" || fail 'missing value refusal was unclear'

# The plan follows the registered provider order regardless of argument order.
run_plan ordered nothing --only lsp,julia,vim,node,polymake,singular,finiteflow32,msolve,git-lfs,go
awk '/^  [a-z]/ {print $1}' "$tmp_dir/ordered.out" > "$tmp_dir/order.out"
printf '%s\n' go git-lfs vim node julia msolve finiteflow32 singular polymake lsp > "$tmp_dir/expected-order.out"
cmp -s "$tmp_dir/order.out" "$tmp_dir/expected-order.out" || fail 'plan ignored provider order'

if grep -Eq '^  (system-base|fonts|desktop-tools|dwm|tex|gpg|macaulay2)[[:space:]]' "$tmp_dir/server.out"; then
    fail 'server profile contains a sudo-only component'
fi

if grep -q '^  email[[:space:]]' "$tmp_dir/server.out"; then
    fail 'server profile must leave email setup opt-in'
fi
grep -q '^  email[[:space:]]' "$tmp_dir/desktop.out" || fail 'desktop profile must include email setup'
run_plan server-email server --enable email
grep -q '^  email[[:space:]]' "$tmp_dir/server-email.out" || fail 'server profile must allow explicit email setup'

if grep -Eq '^  (krita|messengers|media|system-upgrade|remove-nautilus|reset-user-dirs|wipe-suckless)[[:space:]]' "$tmp_dir/desktop.out"; then
    fail 'desktop profile contains an optional or risky component'
fi

run_plan targeted nothing --only core,go --enable media --skip core
grep -q '^  go[[:space:]]' "$tmp_dir/targeted.out" || fail 'targeted plan lost go'
grep -q '^  media[[:space:]]' "$tmp_dir/targeted.out" || fail 'targeted plan lost media'
grep -q '^  core[[:space:]]' "$tmp_dir/targeted.out" && fail 'skip did not remove core'

if "$bootstrap" nothing --enable remove-nautilus --yes > "$tmp_dir/risky.out" 2>&1; then
    fail 'risky noninteractive plan ran without --allow-risky'
fi
grep -q 'require --allow-risky' "$tmp_dir/risky.out" || fail 'risky refusal was unclear'

if "$bootstrap" nothing --only does-not-exist --dry-run > "$tmp_dir/unknown.out" 2>&1; then
    fail 'unknown component was accepted'
fi

mkdir "$tmp_dir/symlink-home"
HOME="$tmp_dir/symlink-home" \
XDG_CONFIG_HOME="$tmp_dir/symlink-home/config" \
DOTFILES_DIR="$repo_dir" \
    "$repo_dir/makesymlinks.sh" --dry server > "$tmp_dir/server-symlinks.out"
grep -q 'config/leaf/config.toml' "$tmp_dir/server-symlinks.out" \
    || fail 'server profile must link Leaf configuration'
grep -q 'config/ssh-agent.bash' "$tmp_dir/server-symlinks.out" \
    || fail 'server profile must link the SSH agent refresh configuration'
grep -q 'scripts/ssh-agent-socket' "$tmp_dir/server-symlinks.out" \
    || fail 'server profile must link the repository SSH agent resolver'
grep -q 'config/nvm/shell.bash' "$tmp_dir/server-symlinks.out" \
    || fail 'server profile must link fast Node shell activation'

HOME="$tmp_dir/symlink-home" XDG_CONFIG_HOME="$tmp_dir/symlink-home/config" DOTFILES_DIR="$repo_dir" \
    "$repo_dir/makesymlinks.sh" --dry nothing --fontconfig --neovim --user-dirs > "$tmp_dir/targeted-symlinks.out"
for asset in fontconfig/fonts.conf nvim user-dirs.dirs user-dirs.conf; do
    grep -q "$asset" "$tmp_dir/targeted-symlinks.out" || fail "$asset targeted link missing"
done
if find "$tmp_dir/symlink-home" -mindepth 1 -print -quit | grep -q .; then
    fail 'makesymlinks --dry created configuration directories'
fi

# Firefox CSS is optional and resolves the named profile without launching it.
firefox_root="$tmp_dir/firefox profiles"
firefox_chrome="$firefox_root/math profile/chrome"
personal_chrome="$firefox_root/personal/chrome"
firefox_styles=(userContent.css userChrome.css)
mkdir -p "$firefox_root/math profile" "$firefox_root/personal"
cat > "$firefox_root/profiles.ini" <<'EOF'
[Profile0]
Name=maths
IsRelative=1
Path=math profile

[Profile1]
Name=personal
IsRelative=1
Path=personal
EOF
FIREFOX_PROFILE_ROOT="$firefox_root" DOTFILES_DIR="$repo_dir" \
    "$repo_dir/makesymlinks.sh" nothing --firefox-maths --dry > "$tmp_dir/firefox-dry.out"
[[ ! -e "$firefox_chrome" ]] || fail 'Firefox CSS dry-run created a chrome directory'
mkdir "$firefox_chrome"
for style in "${firefox_styles[@]}"; do
    grep -Fq -- "$repo_dir/config/firefox/maths/$style -> $firefox_chrome/$style" "$tmp_dir/firefox-dry.out" \
        || fail "Firefox CSS dry-run did not resolve the maths profile for $style"
    printf '/* existing local %s */\n' "$style" > "$firefox_chrome/$style"
done
FIREFOX_PROFILE_ROOT="$firefox_root" DOTFILES_DIR="$repo_dir" \
    "$repo_dir/makesymlinks.sh" nothing --firefox-maths > "$tmp_dir/firefox-link.out"
for style in "${firefox_styles[@]}"; do
    [[ -L "$firefox_chrome/$style" && "$(readlink -- "$firefox_chrome/$style")" == "$repo_dir/config/firefox/maths/$style" ]] \
        || fail "Firefox maths $style was not linked"
done
[[ ! -e "$personal_chrome" ]] || fail 'Firefox maths CSS changed the personal profile'
FIREFOX_PROFILE_ROOT="$firefox_root" DOTFILES_DIR="$repo_dir" \
    "$repo_dir/makesymlinks.sh" nothing --firefox-personal --dry > "$tmp_dir/firefox-personal-dry.out"
grep -Fq -- "$repo_dir/config/firefox/maths/userChrome.css -> $personal_chrome/userChrome.css" "$tmp_dir/firefox-personal-dry.out" \
    || fail 'Firefox CSS dry-run did not resolve the personal profile'
[[ ! -e "$personal_chrome" ]] || fail 'Firefox personal CSS dry-run created a chrome directory'
mkdir "$personal_chrome"
printf '/* personal toolbar */\n' > "$personal_chrome/userChrome.css"
printf '/* personal page styles */\n' > "$personal_chrome/userContent.css"
FIREFOX_PROFILE_ROOT="$firefox_root" DOTFILES_DIR="$repo_dir" \
    "$repo_dir/makesymlinks.sh" nothing --firefox-personal > "$tmp_dir/firefox-personal-link.out"
[[ -L "$personal_chrome/userChrome.css" && "$(readlink -- "$personal_chrome/userChrome.css")" == "$repo_dir/config/firefox/maths/userChrome.css" ]] \
    || fail 'Firefox personal toolbar CSS was not linked'
FIREFOX_PROFILE_ROOT="$firefox_root" DOTFILES_DIR="$repo_dir" \
    "$repo_dir/makesymlinks.sh" nothing --firefox-personal --clean > "$tmp_dir/firefox-personal-clean.out"
[[ ! -e "$personal_chrome/userChrome.css" && ! -L "$personal_chrome/userChrome.css" ]] \
    || fail 'Firefox personal cleanup left toolbar CSS in place'
personal_backups=("$personal_chrome/userChrome.css".bak.*)
[[ ${#personal_backups[@]} -eq 1 && -f "${personal_backups[0]}" ]] \
    || fail 'Firefox personal cleanup did not preserve the toolbar CSS backup'
grep -Fxq '/* personal toolbar */' "${personal_backups[0]}" \
    || fail 'Firefox personal toolbar CSS backup lost its contents'
[[ ! -L "$personal_chrome/userContent.css" ]] && grep -Fxq '/* personal page styles */' "$personal_chrome/userContent.css" \
    || fail 'Firefox personal CSS changed the page styles'
[[ -L "$firefox_chrome/userChrome.css" && -L "$firefox_chrome/userContent.css" ]] \
    || fail 'Firefox personal cleanup changed the maths profile'
FIREFOX_PROFILE_ROOT="$firefox_root" DOTFILES_DIR="$repo_dir" \
    "$repo_dir/makesymlinks.sh" nothing --firefox-maths --clean > "$tmp_dir/firefox-clean.out"
for style in "${firefox_styles[@]}"; do
    firefox_target="$firefox_chrome/$style"
    [[ ! -e "$firefox_target" && ! -L "$firefox_target" ]] || fail "Firefox CSS cleanup left $style in place"
    firefox_backups=("$firefox_target".bak.*)
    [[ ${#firefox_backups[@]} -eq 1 && -f "${firefox_backups[0]}" ]] \
        || fail "Firefox CSS cleanup did not preserve the $style backup"
    grep -Fxq "/* existing local $style */" "${firefox_backups[0]}" \
        || fail "Firefox $style backup lost its contents"
done

# Inspection must not change source permissions, even when a script needs chmod.
mkdir -p "$tmp_dir/symlink-assets/scripts"
printf '#!/usr/bin/env bash\n' > "$tmp_dir/symlink-assets/scripts/example"
chmod 0644 "$tmp_dir/symlink-assets/scripts/example"
HOME="$tmp_dir/symlink-home" XDG_CONFIG_HOME="$tmp_dir/symlink-home/config" \
DOTFILES_DIR="$tmp_dir/symlink-assets" \
    "$repo_dir/makesymlinks.sh" --dry server > "$tmp_dir/symlink-permissions.out"
[[ "$(stat -c '%a' "$tmp_dir/symlink-assets/scripts/example")" == 644 ]] \
    || fail 'makesymlinks --dry changed source permissions'

# A minimal source fixture isolates Codex profile selection from other tools.
codex_home="$tmp_dir/codex home"
codex_repo="$tmp_dir/codex-dotfiles"
codex_source="$repo_dir/config/codex/dotfiles.config.toml"
mkdir -p "$codex_repo/config" "$codex_home/.ssh" "$codex_home/.gnupg"
ln -s "$repo_dir/config/codex" "$codex_repo/config/codex"
for profile in desktop server nothing test; do
    HOME="$codex_home" CODEX_HOME= DOTFILES_DIR="$codex_repo" \
        "$repo_dir/makesymlinks.sh" --dry "$profile" > "$tmp_dir/codex-$profile.out"
    case "$profile" in
        desktop|server)
            grep -Fq -- "-> $codex_home/.codex/dotfiles.config.toml" "$tmp_dir/codex-$profile.out" \
                || fail "$profile profile must sync Codex preferences in the default location"
            ;;
        nothing|test)
            if grep -Fq 'dotfiles.config.toml' "$tmp_dir/codex-$profile.out"; then
                fail "$profile profile unexpectedly selected Codex preferences"
            fi
            ;;
    esac
done
[[ ! -e "$codex_home/.codex" ]] || fail 'Codex profile dry-run created CODEX_HOME'

codex_target="$codex_home/custom codex/dotfiles.config.toml"
HOME="$codex_home" CODEX_HOME="${codex_target%/*}" DOTFILES_DIR="$repo_dir" \
    "$repo_dir/makesymlinks.sh" --dry nothing --codex > "$tmp_dir/codex-targeted.out"
grep -Fq -- "$codex_source -> $codex_target" "$tmp_dir/codex-targeted.out" \
    || fail 'targeted Codex sync ignored CODEX_HOME'
[[ ! -e "${codex_target%/*}" ]] || fail 'targeted Codex dry-run created CODEX_HOME'

mkdir -p "${codex_target%/*}/sessions"
printf 'model = "host-local-model"\n' > "$codex_target"
for file in config.toml auth.json history.jsonl sessions/local-state; do
    printf 'host-local %s\n' "$file" > "${codex_target%/*}/$file"
done
HOME="$codex_home" CODEX_HOME="${codex_target%/*}" DOTFILES_DIR="$repo_dir" \
    "$repo_dir/makesymlinks.sh" nothing --codex > "$tmp_dir/codex-link.out"
[[ -f "$codex_target" && ! -L "$codex_target" ]] \
    || fail 'Codex profile must be a regular local file'
codex_backups=("$codex_target".bak.*)
[[ ${#codex_backups[@]} -eq 1 && -f "${codex_backups[0]}" ]] \
    || fail 'existing Codex profile was not backed up exactly once'
grep -qx 'model = "host-local-model"' "${codex_backups[0]}" || fail 'Codex profile backup lost its contents'
HOME="$codex_home" CODEX_HOME="${codex_target%/*}" DOTFILES_DIR="$repo_dir" \
    "$repo_dir/makesymlinks.sh" nothing --codex > "$tmp_dir/codex-repeat.out"
grep -Fq "Local Codex profile already current: $codex_target" "$tmp_dir/codex-repeat.out" \
    || fail 'repeated Codex setup did not preserve the existing local profile'
codex_backups=("$codex_target".bak.*)
[[ ${#codex_backups[@]} -eq 1 ]] || fail 'repeated Codex setup created another backup'
for file in config.toml auth.json history.jsonl sessions/local-state; do
    [[ ! -L "${codex_target%/*}/$file" ]] || fail "Codex setup linked host-local $file"
    [[ "$(cat "${codex_target%/*}/$file")" == "host-local $file" ]] \
        || fail "Codex setup changed host-local $file"
done

mkdir "$tmp_dir/empty-home"
HOME="$tmp_dir/empty-home" \
XDG_CONFIG_HOME="$tmp_dir/empty-home/config" \
XDG_DATA_HOME="$tmp_dir/empty-home/data" \
XDG_CACHE_HOME="$tmp_dir/empty-home/cache" \
XDG_STATE_HOME="$tmp_dir/empty-home/state" \
    "$bootstrap" desktop --dry-run > "$tmp_dir/no-write.out"
if find "$tmp_dir/empty-home" -mindepth 1 -print -quit | grep -q .; then
    fail 'dry-run wrote to HOME or an XDG directory'
fi

HOME="$tmp_dir/empty-home" XDG_STATE_HOME="$tmp_dir/empty-home/state" \
    "$bootstrap" --list > "$tmp_dir/list-no-write.out"
if find "$tmp_dir/empty-home" -mindepth 1 -print -quit | grep -q .; then fail 'listing wrote to HOME'; fi

(cd "$tmp_dir" && "$bootstrap" nothing --only leaf --dry-run) > "$tmp_dir/other-directory.out"
grep -q '^  leaf[[:space:]]' "$tmp_dir/other-directory.out" || fail 'bootstrap depends on current directory'

mkdir "$tmp_dir/empty-run"
HOME="$tmp_dir/empty-run" \
XDG_CONFIG_HOME="$tmp_dir/empty-run/config" \
XDG_DATA_HOME="$tmp_dir/empty-run/data" \
XDG_CACHE_HOME="$tmp_dir/empty-run/cache" \
XDG_STATE_HOME="$tmp_dir/empty-run/state" \
    "$bootstrap" nothing --yes > "$tmp_dir/empty-run.out"
grep -q '^status=success$' "$tmp_dir/empty-run/state/bootstrap/last-run" \
    || fail 'successful run status was not recorded under XDG_STATE_HOME'
grep -q '^selected_components=$' "$tmp_dir/empty-run/state/bootstrap/last-run" \
    || fail 'empty run reported components that were not selected'

bash "$repo_dir/tests/bootstrap_runner.sh"
bash "$repo_dir/tests/bootstrap_git.sh"
bash "$repo_dir/tests/science_sources.sh"
bash "$repo_dir/tests/bootstrap_cli_tools.sh"
bash "$repo_dir/tests/nerd_fonts_installer.sh"
bash "$repo_dir/tests/graph_easy_installer.sh"
bash "$repo_dir/tests/ssh_agent.sh"
bash "$repo_dir/tests/lsp_installers.sh"
bash "$repo_dir/tests/pysecdec_installer.sh"
bash "$repo_dir/tests/nvm_shell.sh"
bash "$repo_dir/tests/amflow_installer.sh"
bash "$repo_dir/tests/codex_profile.sh"
bash "$repo_dir/tests/makesymlinks_cli.sh"

printf 'bootstrap CLI checks passed\n'
