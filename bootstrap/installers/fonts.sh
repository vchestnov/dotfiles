#!/usr/bin/env bash
set -Eeuo pipefail

install_fonts() {
    local DOTFILES_DIR
    log_section "FONT CONFIGURATION"

    # Font-based emoji crash fix - install proper fonts and configure fontconfig
    log_info "Installing fonts and configuring fontconfig to prevent emoji crashes..."

    # Install essential fonts including non-color emoji fonts
    refresh_sudo
    apt_install \
        fonts-liberation \
        fonts-liberation2 \
        fonts-dejavu \
        fonts-dejavu-core \
        fonts-dejavu-extra \
        fonts-noto-mono \
        fonts-noto-core \
        fonts-symbola \
        fonts-font-awesome \
        fonts-powerline \
        fonts-jetbrains-mono

    DOTFILES_DIR="$SCRIPT_DIR" "$SCRIPT_DIR/makesymlinks.sh" nothing --fontconfig

    fc-cache -fv
}

install_nerd_fonts() {
    local font=SymbolsNerdFontMono-Regular.ttf
    local font_dir="$XDG_DATA_HOME/fonts/nerd-fonts"
    local cache_dir="$XDG_CACHE_HOME/bootstrap/downloads/nerd-fonts-$NERD_FONT_VERSION"
    local target="$font_dir/$font" cached_font="$cache_dir/$font"
    local url="https://raw.githubusercontent.com/ryanoasis/nerd-fonts/v$NERD_FONT_VERSION/patched-fonts/NerdFontsSymbolsOnly/$font"
    local downloaded staged_font

    if [[ ! -f "$target" || -L "$target" ]] ||
        ! printf '%s  %s\n' "$NERD_FONT_SHA256" "$target" | sha256sum --check --status; then
        mkdir -p "$cache_dir"
        if [[ ! -f "$cached_font" ]] ||
            ! printf '%s  %s\n' "$NERD_FONT_SHA256" "$cached_font" | sha256sum --check --status; then
            log_info "Downloading Symbols Nerd Font Mono $NERD_FONT_VERSION"
            downloaded=$(mktemp "$cache_dir/.$font.XXXXXX")
            if ! download_file "$url" "$downloaded" ||
                ! printf '%s  %s\n' "$NERD_FONT_SHA256" "$downloaded" | sha256sum --check -; then
                rm -f -- "$downloaded"
                log_error "Could not download or verify Symbols Nerd Font Mono $NERD_FONT_VERSION."
                return 1
            fi
            mv -fT -- "$downloaded" "$cached_font"
        fi

        mkdir -p "$font_dir"
        staged_font=$(mktemp "$font_dir/.$font.XXXXXX")
        if ! install -m 0644 "$cached_font" "$staged_font" || ! mv -fT -- "$staged_font" "$target"; then
            rm -f -- "$staged_font"
            return 1
        fi
    fi

    if command -v fc-cache >/dev/null 2>&1; then
        fc-cache -f "$font_dir"
    fi
    log_success "Symbols Nerd Font Mono $NERD_FONT_VERSION available at $target"
}
