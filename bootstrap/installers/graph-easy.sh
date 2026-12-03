#!/usr/bin/env bash
set -Eeuo pipefail

install_graph_easy() {
    local version="$GRAPH_EASY_VERSION"
    local prefix="${GRAPH_EASY_INSTALL_PREFIX:-$XDG_DATA_HOME/graph-easy/$version}"
    local source_dir="$SRC_DIR/graph-easy-$version"
    local archive="$XDG_CACHE_HOME/bootstrap/downloads/Graph-Easy-$version.tar.gz"
    local url="${GRAPH_EASY_TARBALL_URL:-https://cpan.metacpan.org/authors/id/S/SH/SHLOMIF/Graph-Easy-$version.tar.gz}"
    local required perl_binary build_dir quoted_perl quoted_lib quoted_script

    for required in perl make sha256sum; do
        if ! command -v "$required" >/dev/null 2>&1; then
            log_error "Graph::Easy requires $required; provision it before rerunning this component."
            return 1
        fi
    done
    perl_binary=$(command -v perl)
    if [[ -L "$prefix" ]]; then
        log_error "Refusing to install Graph::Easy through a symlinked prefix: $prefix"
        return 1
    fi
    if [[ ! "$GRAPH_EASY_TARBALL_SHA256" =~ ^[[:xdigit:]]{64}$ ]]; then
        log_error 'GRAPH_EASY_TARBALL_SHA256 must contain the release archive SHA-256 checksum.'
        return 1
    fi

    mkdir -p "${archive%/*}" "$BUILD_DIR"
    if [[ ! -f "$archive" ]]; then
        log_info "Downloading Graph::Easy $version source release: $url"
        download_file "$url" "$archive"
    fi
    printf '%s  %s\n' "$GRAPH_EASY_TARBALL_SHA256" "$archive" | sha256sum -c -
    prepare_source_from_tarball "$url" "$archive" "$source_dir" "$source_dir/Makefile.PL"

    # MakeMaker writes into the working directory. Keep generated files in a
    # fresh cached copy, leaving the extracted source tree available for inspection.
    build_dir=$(mktemp -d "$BUILD_DIR/graph-easy-$version.XXXXXX")
    cp -a "$source_dir/." "$build_dir/"
    (
        cd "$build_dir"
        PERL_MM_OPT= PERL_MB_OPT= "$perl_binary" Makefile.PL "INSTALL_BASE=$prefix"
        build_and_install "Graph::Easy $version"
    )

    # Upstream's --version exits with status 2; check the installed module instead.
    "$perl_binary" -I "$prefix/lib/perl5" -MGraph::Easy -e '
        die "Unexpected Graph::Easy version: $Graph::Easy::VERSION\n"
            unless $Graph::Easy::VERSION eq $ARGV[0];
        print "Graph::Easy $Graph::Easy::VERSION\n";
    ' "$version"

    printf -v quoted_perl '%q' "$perl_binary"
    printf -v quoted_lib '%q' "$prefix/lib/perl5"
    printf -v quoted_script '%q' "$prefix/bin/graph-easy"
    write_generated_file "$BIN_DIR/graph-easy" 0755 <<EOF
#!/usr/bin/env bash
set -Eeuo pipefail
exec $quoted_perl -I $quoted_lib $quoted_script "\$@"
EOF
    log_success "Graph::Easy $version installed; launcher available at $BIN_DIR/graph-easy"
}
