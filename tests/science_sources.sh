#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
source "$repo_dir/bootstrap/lib.sh"
source "$repo_dir/bootstrap/installers/science.sh"
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

upstream="$tmp_dir/upstream"
git init -q --initial-branch=main "$upstream"
git -C "$upstream" config user.name 'Science sources fixture'
git -C "$upstream" config user.email fixture@example.invalid
printf '(* interface fixture *)\n' > "$upstream/Singular.m"
git -C "$upstream" add Singular.m
git -C "$upstream" commit -qm fixture

# The independently selectable interface needs no native library builds.
SCI_REPOS_DIR="$tmp_dir/sources with spaces"
SINGULAR_INTERFACE_REPO_URL=$upstream install_singular_interface
[[ -f "$SCI_REPOS_DIR/singular/Singular.m" ]] || fail 'lowercase interface directory was not installed'
[[ ! -e "$SCI_REPOS_DIR/Singular" ]] || fail 'uppercase interface directory was created'
SINGULAR_INTERFACE_REPO_URL=$upstream install_singular_interface

# A fresh external-package checkout creates dev from its local main branch.
FF_EXT_PACKAGES_REPO_URL=$upstream install_ff_ext_packages
checkout="$SCI_REPOS_DIR/ff_ext_packages"
[[ $(git -C "$checkout" branch --show-current) == dev ]] || fail 'fresh external packages must use dev'
[[ $(git -C "$checkout" config branch.dev.remote) == . ]] || fail 'dev must track its local base'
[[ $(git -C "$checkout" config branch.dev.merge) == refs/heads/main ]] || fail 'local main tracking was not recorded'
git -C "$checkout" config user.name 'Science sources fixture'
git -C "$checkout" config user.email fixture@example.invalid
printf 'local identities\n' > "$checkout/local"
git -C "$checkout" add local
git -C "$checkout" commit -qm local
before=$(git -C "$checkout" rev-parse HEAD)
FF_EXT_PACKAGES_REPO_URL=$upstream install_ff_ext_packages
[[ $(git -C "$checkout" branch --show-current) == dev ]] || fail 'external-package work branch was changed'
[[ $(git -C "$checkout" rev-parse HEAD) == "$before" ]] || fail 'external-package local work was lost'

# Capture FiniteFlow's source selection before configure/build can run.
cat > "$tmp_dir/finiteflow-selection.sh" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
source "$TEST_REPO/bootstrap/lib.sh"
source "$TEST_REPO/bootstrap/installers/science.sh"
setup_science_environment() { SCI_JOBS=1; }
clone_or_update() { printf '%s\n' "$@" > "$TEST_ARGUMENTS"; exit 0; }
install_finiteflow
EOF
export TEST_REPO=$repo_dir TEST_ARGUMENTS="$tmp_dir/arguments"
export HOME="$tmp_dir/home" SCI_PREFIX="$tmp_dir/prefix"
export FINITEFLOW_DEV_DIR="$tmp_dir/custom finiteflow" FINITEFLOW_REPO_URL=$upstream
bash "$tmp_dir/finiteflow-selection.sh"
mapfile -t arguments < "$TEST_ARGUMENTS"
[[ ${arguments[0]} == "$upstream" && ${arguments[1]} == "$FINITEFLOW_DEV_DIR" && ${arguments[2]} == exp ]] \
    || fail 'fresh FiniteFlow checkout must support the configured fork/path and select exp'
mkdir -p "$FINITEFLOW_DEV_DIR/.git"
bash "$tmp_dir/finiteflow-selection.sh"
mapfile -t arguments < "$TEST_ARGUMENTS"
[[ ${arguments[2]} == '' ]] || fail 'existing FiniteFlow branch must be preserved by default'
FINITEFLOW_GIT_REF=future-work bash "$tmp_dir/finiteflow-selection.sh"
mapfile -t arguments < "$TEST_ARGUMENTS"
[[ ${arguments[2]} == future-work ]] || fail 'explicit FiniteFlow ref override was ignored'

printf 'scientific source selection checks passed\n'
