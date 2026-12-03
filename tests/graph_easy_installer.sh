#!/usr/bin/env bash
set -Eeuo pipefail

# Use real Perl/Make with a tiny local distribution; no CPAN access is needed.
repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
export TEST_GRAPH_EASY_REPO="$repo_dir" TEST_GRAPH_EASY_ROOT="$tmp_dir"
export HOME="$tmp_dir/home with spaces and 'quotes'"
export XDG_CONFIG_HOME="$HOME/config" XDG_DATA_HOME="$HOME/data"
export XDG_CACHE_HOME="$HOME/cache" XDG_STATE_HOME="$HOME/state"
export SRC_DIR="$HOME/sources" BUILD_DIR="$HOME/build" BIN_DIR="$HOME/bin"
export GRAPH_EASY_VERSION=0.76
unset GRAPH_EASY_INSTALL_PREFIX GRAPH_EASY_TARBALL_URL

make_fixture() {
    local version=$1 source_dir="$tmp_dir/distribution/Graph-Easy"
    mkdir -p "$source_dir/lib/Graph" "$source_dir/bin"
    printf 'package Graph::Easy;\nour $VERSION = "%s";\n1;\n' "$version" > "$source_dir/lib/Graph/Easy.pm"
    cat > "$source_dir/Makefile.PL" <<'EOF'
use ExtUtils::MakeMaker;
exit 23 if $ENV{TEST_GRAPH_EASY_FAIL_BUILD};
WriteMakefile(
    NAME => 'Graph::Easy', VERSION_FROM => 'lib/Graph/Easy.pm',
    EXE_FILES => ['bin/graph-easy'], PL_FILES => {},
);
EOF
    cat > "$source_dir/bin/graph-easy" <<'EOF'
#!/usr/bin/perl
use strict;
use warnings;
use Graph::Easy;
if (@ARGV && $ARGV[0] eq '--version') {
    print "$Graph::Easy::VERSION\n";
    exit 2;
}
my $input = do { local $/; <STDIN> };
print "$Graph::Easy::VERSION|$input";
print join('|', @ARGV), "\n";
EOF
    tar -czf "$tmp_dir/fixture.tar.gz" -C "$tmp_dir/distribution" Graph-Easy
    GRAPH_EASY_TARBALL_SHA256=$(sha256sum "$tmp_dir/fixture.tar.gz")
    export GRAPH_EASY_TARBALL_SHA256=${GRAPH_EASY_TARBALL_SHA256%% *}
}

cat > "$tmp_dir/install" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR=$TEST_GRAPH_EASY_REPO
source "$SCRIPT_DIR/bootstrap/paths.sh"
source "$SCRIPT_DIR/bootstrap/versions.sh"
source "$SCRIPT_DIR/bootstrap/lib.sh"
source "$SCRIPT_DIR/bootstrap/registry.sh"
source "$SCRIPT_DIR/bootstrap/runner.sh"
source "$SCRIPT_DIR/bootstrap/installers/graph-easy.sh"
BOOTSTRAP_PROFILE=nothing
preflight() { :; }
sudo() { printf 'sudo called\n' > "$TEST_GRAPH_EASY_ROOT/sudo"; return 99; }
download_file() {
    printf '%s\n' "$1" >> "$TEST_GRAPH_EASY_ROOT/downloads"
    cp "$TEST_GRAPH_EASY_ROOT/fixture.tar.gz" "$2"
}
register_component graph-easy --installer install_graph_easy --file graph-easy.sh --method fixture
SELECTED_COMPONENTS=(graph-easy)
execute_plan
EOF

# An existing launcher symlink must be replaced without writing into its target.
mkdir -p "$BIN_DIR" "$tmp_dir/host-perl/Graph"
printf 'keep this launcher\n' > "$tmp_dir/managed-launcher"
ln -s "$tmp_dir/managed-launcher" "$BIN_DIR/graph-easy"
printf 'package Graph::Easy; our $VERSION = "9.99"; 1;\n' > "$tmp_dir/host-perl/Graph/Easy.pm"
export PERL5LIB="$tmp_dir/host-perl"
export PERL_MM_OPT="INSTALL_BASE=$tmp_dir/unwanted-prefix" BUILD_JOBS=1
make_fixture "$GRAPH_EASY_VERSION"
bash "$tmp_dir/install" > "$tmp_dir/install.log" 2>&1
[[ ! -L "$BIN_DIR/graph-easy" && -x "$BIN_DIR/graph-easy" ]] || fail 'launcher was not safely installed'
[[ $(cat "$tmp_dir/managed-launcher") == 'keep this launcher' ]] || fail 'installer wrote through a launcher symlink'
result=$(printf '[A] -> [B]\n' | "$BIN_DIR/graph-easy" --as=ascii 'argument with spaces')
[[ "$result" == $'0.76|[A] -> [B]\n--as=ascii|argument with spaces' ]] || fail 'launcher lost its private modules, stdin, or arguments'
[[ $(perl -MGraph::Easy -e 'print $Graph::Easy::VERSION') == 9.99 ]] || fail 'installer changed global Perl module lookup'
[[ ! -e "$tmp_dir/unwanted-prefix" && ! -e "$tmp_dir/sudo" ]] || fail 'installer escaped its private prefix or used sudo'
[[ ! -e "$SRC_DIR/graph-easy-0.76/Makefile" && ! -e "$SRC_DIR/graph-easy-0.76/blib" ]] || fail 'build polluted extracted sources'
grep -qxF 'https://cpan.metacpan.org/authors/id/S/SH/SHLOMIF/Graph-Easy-0.76.tar.gz' "$tmp_dir/downloads"
grep -qx 'completed_components=graph-easy' "$XDG_STATE_HOME/bootstrap/last-run"

bash "$tmp_dir/install" >> "$tmp_dir/install.log" 2>&1
[[ $(wc -l < "$tmp_dir/downloads") == 1 ]] || fail 'rerun downloaded the source archive again'
backups=("$BIN_DIR/graph-easy".backup.*)
[[ ${#backups[@]} == 1 && -L "${backups[0]}" ]] || fail 'rerun created an unnecessary launcher backup'
launcher_before=$(sha256sum "$BIN_DIR/graph-easy")

# Reject a changed archive before creating a build or replacing the launcher.
if GRAPH_EASY_TARBALL_SHA256=$(printf '%064d' 0) bash "$tmp_dir/install" > "$tmp_dir/checksum.log" 2>&1; then
    fail 'accepted a source archive with the wrong checksum'
fi
grep -q 'FAILED' "$tmp_dir/checksum.log" || fail 'checksum refusal was unclear'
[[ $(sha256sum "$BIN_DIR/graph-easy") == "$launcher_before" ]] || fail 'checksum failure replaced a working launcher'
grep -qx 'failed_component=graph-easy' "$XDG_STATE_HOME/bootstrap/last-run"

if TEST_GRAPH_EASY_FAIL_BUILD=1 bash "$tmp_dir/install" > "$tmp_dir/build-failure.log" 2>&1; then
    fail 'ignored a failed Makefile.PL'
fi
grep -qx 'exit_code=23' "$XDG_STATE_HOME/bootstrap/last-run"
[[ $(sha256sum "$BIN_DIR/graph-easy") == "$launcher_before" ]] || fail 'build failure replaced a working launcher'

# A version upgrade keeps the old private installation and switches the launcher.
GRAPH_EASY_VERSION=0.77
make_fixture "$GRAPH_EASY_VERSION"
bash "$tmp_dir/install" >> "$tmp_dir/install.log" 2>&1
result=$(printf 'upgrade\n' | "$BIN_DIR/graph-easy")
[[ "$result" == $'0.77|upgrade' ]] || fail 'version upgrade did not switch the launcher'
[[ -f "$XDG_DATA_HOME/graph-easy/0.76/lib/perl5/Graph/Easy.pm" ]] || fail 'version upgrade removed the previous installation'
[[ $(wc -l < "$tmp_dir/downloads") == 2 ]] || fail 'version upgrade did not use its own source archive'
backups=("$BIN_DIR/graph-easy".backup.*)
[[ ${#backups[@]} == 2 ]] || fail 'version upgrade did not back up the previous launcher'
grep -qx 'status=success' "$XDG_STATE_HOME/bootstrap/last-run"

ln -s "$XDG_DATA_HOME/graph-easy/0.77" "$tmp_dir/linked-prefix"
if GRAPH_EASY_INSTALL_PREFIX="$tmp_dir/linked-prefix" bash "$tmp_dir/install" > "$tmp_dir/prefix.log" 2>&1; then
    fail 'installed through a symlinked private prefix'
fi
grep -q 'symlinked prefix' "$tmp_dir/prefix.log" || fail 'symlinked prefix refusal was unclear'
printf 'Graph::Easy installer checks passed\n'
