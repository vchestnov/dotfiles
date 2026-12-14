#!/usr/bin/env bash
set -Eeuo pipefail # Exit on error, undefined var; fail pipelines

# ============================================================
# Symlink dotfiles into $HOME
#
# - By default assumes dotfiles live in "$HOME/dotfiles"
# - You can override with:
#       DOTFILES_DIR=/some/where ./makesymlinks.sh
# - Existing files are backed up with a timestamp suffix
# ============================================================

DOTFILES_DIR="${DOTFILES_DIR:-$HOME/dotfiles}"
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
CODEX_HOME="${CODEX_HOME:-$HOME/.codex}"

DRY_RUN=0
CLEAN=0

# =============================================================================
# SETUP: tools
# =============================================================================

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Logging functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_section() {
    echo -e "\n${CYAN}=== $1 ===${NC}\n"
}

# Interactive prompt function
prompt_continue() {
    local message=${1:-"Continue with next section?"}
    local auto_continue=${AUTO_CONTINUE:-false}
    
    if [ "$auto_continue" = "true" ]; then
        log_info "Auto-continue enabled, proceeding..."
        return 0
    fi
    
    echo -e "\n${YELLOW}CHECKPOINT:${NC} $message"
    echo "Options:"
    echo "  [Enter] - Continue"
    echo "  s - Skip this section"
    echo "  q - Quit script"
    echo "  a - Auto-continue for rest of script"
    
    while true; do
        read -p "Choice: " choice
        case $choice in
            ""|c|y|yes) return 0 ;;
            s|skip) return 1 ;;
            q|quit|exit) 
                log_info "Script interrupted by user"
                exit 0 
                ;;
            a|auto)
                export AUTO_CONTINUE=true
                log_info "Auto-continue enabled for remainder of script"
                return 0
                ;;
            *) echo "Invalid choice. Use Enter, s, q, or a" ;;
        esac
    done
}

# Error handling with context
handle_error() {
    local exit_code=$?
    local line_number=$1
    log_error "Script failed at line $line_number with exit code $exit_code"
    log_error "Last command: $BASH_COMMAND"
    echo -e "\nYou can:"
    echo "1. Fix the issue and re-run the script"
    echo "2. Skip the failed section and continue manually"
    echo "3. Check the logs above for more details"
    exit $exit_code
}

# Set up error trap
trap 'handle_error $LINENO' ERR

# Helpers
ensure_dir() {
    if (( CLEAN )); then return 0; fi
    if [ ! -d "$1" ]; then
        if (( DRY_RUN )); then
            log_info "[dry-run] Would create directory: $1"
            return 0
        fi
        mkdir -p "$1"
        log_info "Created directory: $1"
    fi
}

set_directory_permissions() {
    if (( CLEAN )); then return 0; fi
    if (( DRY_RUN )); then
        log_info "[dry-run] Would set directory permissions: $1 $2"
        return 0
    fi
    chmod "$1" "$2"
}

backup_path() {
    local target=$1
    local ts
    ts=$(date +%Y%m%d%H%M%S)
    printf '%s.bak.%s' "$target" "$ts"
}

link_file() {
    local src=$1
    local dest=$2
    local label=${3:-}

    if (( CLEAN )); then
        clean_link "$src" "$dest" "$label"
        return 0
    fi

    if [ ! -e "$src" ] && [ ! -L "$src" ]; then
        log_warn "Source missing, skipping: $src${label:+ ($label)}"
        return 0
    fi

    if (( DRY_RUN )); then
        log_info "[dry-run] Would link: $src -> $dest${label:+ ($label)}"
        return
    fi

    mkdir -p "$(dirname "$dest")"

    # Already a symlink at dest?
    if [ -L "$dest" ]; then
        local current
        current=$(readlink -- "$dest" || true)
        if [ "$current" = "$src" ]; then
            log_info "Symlink already correct: $dest -> $src${label:+ ($label)}"
            return 0
        else
            log_warn "Replacing existing symlink: $dest -> $current (new: $src)"
            rm -f -- "$dest"
        fi

    # Regular file or directory: back it up
    elif [ -e "$dest" ]; then
        local backup
        backup=$(backup_path "$dest")
        log_warn "Backing up existing path: $dest -> $backup"
        mv -- "$dest" "$backup"
    fi

    ln -s -- "$src" "$dest"
    log_info "Linked: $dest -> $src${label:+ ($label)}"
}

clean_link() {
    local src=$1 dest=$2 label=${3:-} current resolved parent
    [[ -L "$dest" ]] || return 0
    current=$(readlink -- "$dest")
    if [[ "$current" == /* ]]; then
        resolved=$(realpath -ms -- "$current")
    else
        resolved=$(realpath -ms -- "$(dirname -- "$dest")/$current")
    fi
    if [[ "$resolved" != "$(realpath -ms -- "$src")" ]]; then
        log_info "Preserving custom symlink: $dest -> $current"
        return 0
    fi
    # Unlink the destination entry, never an entry reached through a parent
    # symlink into the checkout (including links tracked by the repository).
    parent=$(realpath -m -- "$(dirname -- "$dest")")
    if [[ "$parent" == "$DOTFILES_REAL_DIR" || "$parent" == "$DOTFILES_REAL_DIR/"* \
        || "$parent" == "$SCRIPT_REAL_DIR" || "$parent" == "$SCRIPT_REAL_DIR/"* ]]; then
        log_warn "Preserving symlink inside the repository: $dest"
        return 0
    fi
    if (( DRY_RUN )); then
        log_info "[dry-run] Would remove symlink: $dest -> $current${label:+ ($label)}"
    else
        rm -- "$dest"
        log_info "Removed symlink: $dest -> $current${label:+ ($label)}"
    fi
}

link_directory_entries() {
    local source_dir=$1 destination_dir=$2 label=$3 executable=${4:-0} entry
    if (( CLEAN )); then
        # Enumerate destinations so links to deleted source entries are found.
        for entry in "$destination_dir"/*; do
            [[ -L "$entry" ]] || continue
            clean_link "$source_dir/${entry##*/}" "$entry" "$label"
        done
        return 0
    fi
    [[ -d "$source_dir" ]] || return 0
    ensure_dir "$destination_dir"
    for entry in "$source_dir"/*; do
        if (( executable )); then
            [[ -f "$entry" ]] || continue
        else
            [[ -e "$entry" ]] || continue
        fi
        link_file "$entry" "$destination_dir/${entry##*/}" "$label"
        if (( executable && ! DRY_RUN )); then chmod +x "$entry"; fi
    done
}

sync_codex_profile() {
    local source="$DOTFILES_DIR/config/codex/dotfiles.config.toml"
    local -a arguments=()
    if (( CLEAN )); then
        log_info "Preserving host-local Codex profile and defaults snapshot: $CODEX_HOME"
        return 0
    fi
    if [[ ! -f "$source" ]]; then
        log_warn "Source missing, skipping: $source (Codex shared defaults)"
        return 0
    fi
    if (( DRY_RUN )); then arguments+=(--dry-run); fi
    python3 "$SCRIPT_DIR/scripts/lib/codex-profile.py" "${arguments[@]}" \
        "$source" "$CODEX_HOME/dotfiles.config.toml"
}

link_firefox_styles() {
    local name=$1 profile
    profile=$(python3 "$SCRIPT_DIR/scripts/lib/firefox-profile.py" --print-path "$name")
    link_file "$DOTFILES_DIR/config/firefox/maths/userChrome.css" \
              "$profile/chrome/userChrome.css" "Firefox $name toolbar and notifications"
    if [[ "$name" == maths ]]; then
        link_file "$DOTFILES_DIR/config/firefox/maths/userContent.css" \
                  "$profile/chrome/userContent.css" "Firefox maths New Tab shortcuts"
    fi
}

# =============================================================================
# SETUP: profile selection 
# =============================================================================

# You can call this script as:
#   ./makesymlinks.sh            # default profile: desktop
#   ./makesymlinks.sh server     # use server profile
# or set BOOTSTRAP_PROFILE in the environment.

BOOTSTRAP_PROFILE="${BOOTSTRAP_PROFILE:-desktop}"
profile_seen=0
LINK_OPTIONS=()
while (( $# )); do
    case "$1" in
        --dry) DRY_RUN=1 ;;
        --clean) CLEAN=1 ;;
        desktop|server|nothing|test)
            if (( profile_seen )); then log_error 'Only one profile may be selected.'; exit 2; fi
            BOOTSTRAP_PROFILE=$1
            profile_seen=1
            ;;
        --codex|--firefox-maths|--firefox-personal|--fontconfig|--neovim|--user-dirs) LINK_OPTIONS+=("$1") ;;
        -h|--help)
            cat <<'EOF'
Usage: makesymlinks.sh [PROFILE] [--dry] [--clean] [LINK OPTIONS]

Profiles: desktop (default), server, nothing, test
Options may appear before or after the profile.
  --dry          inspect without changing files or permissions
  --clean        remove matching repository symlinks for the selected profile
  --codex        sync host-local Codex preferences (preserved by --clean)
  --firefox-maths link toolbar and New Tab CSS into the existing Firefox maths profile
  --firefox-personal link toolbar CSS into the existing Firefox personal profile
  --fontconfig   include font configuration
  --neovim       include Neovim configuration
  --user-dirs    include XDG user directory configuration

Cleanup preserves regular files, custom symlinks, directories, and backups.
It does not restore backups or distinguish links made by different runs.
EOF
            exit 0
            ;;
        *) log_error "Unknown profile or link option: $1"; exit 2 ;;
    esac
    shift
done

log_info "Using bootstrap profile: $BOOTSTRAP_PROFILE"

# Default feature flags for desktop profile
DO_CORE=1         # core directories, shell basics
DO_EXPERIMENTAL=0 # dev stub
DO_FZF=1
DO_GIT=1
DO_GO=1
DO_GPG=1
DO_GUI=1          # GUI stuff for desktop
DO_SCI=1          # scientific env
DO_SSH=1
DO_TEX=1
DO_USER=1         # User scripts
DO_VIFM=1
DO_WOLFRAM=1
DO_TEMPLATES=1
DO_KRITA=1
DO_NPM=1
DO_NEOVIM=1
DO_TREE_SITTER=1  # bootstrap-only tool install flag; kept here for profile parity
DO_LEAF=1
DO_CODEX=1
DO_FIREFOX_MATHS=0
DO_FIREFOX_PERSONAL=0

case "$BOOTSTRAP_PROFILE" in
    desktop)
        # defaults already represent desktop
        ;;
    server)
        DO_CORE=1
        DO_EXPERIMENTAL=0
        DO_FZF=1
        DO_GIT=1
        DO_GO=1
        DO_GPG=0
        DO_GUI=0
        DO_SCI=1
        DO_SSH=0
        DO_TEX=0
        DO_USER=1
        DO_VIFM=0
        DO_WOLFRAM=1
        DO_TEMPLATES=0
        DO_KRITA=0
        DO_NPM=0
        DO_NEOVIM=1
        DO_TREE_SITTER=1
        DO_LEAF=1
        DO_CODEX=1
        ;;
    nothing)
        DO_CORE=0
        DO_EXPERIMENTAL=0
        DO_FZF=0
        DO_GIT=0
        DO_GO=0
        DO_GPG=0
        DO_GUI=0
        DO_SCI=0
        DO_SSH=0
        DO_TEX=0
        DO_USER=0
        DO_VIFM=0
        DO_WOLFRAM=0
        DO_TEMPLATES=0
        DO_KRITA=0
        DO_NPM=0
        DO_NEOVIM=0
        DO_TREE_SITTER=0
        DO_LEAF=0
        DO_CODEX=0
        ;;
    test)
        DO_CORE=0
        DO_EXPERIMENTAL=0
        DO_FZF=0
        DO_GIT=0
        DO_GO=0
        DO_GPG=0
        DO_GUI=0
        DO_SCI=0
        DO_SSH=0
        DO_TEX=0
        DO_USER=0
        DO_VIFM=0
        DO_WOLFRAM=0
        DO_TEMPLATES=0
        DO_KRITA=0
        DO_NPM=0
        DO_NEOVIM=0
        DO_TREE_SITTER=0
        DO_LEAF=1
        DO_CODEX=0
        ;;
    *)
        log_error "Unknown profile '$BOOTSTRAP_PROFILE'!"
        exit 1
        ;;
esac

DO_FONTCONFIG=$DO_GUI
DO_USER_DIRS=0
for option in "${LINK_OPTIONS[@]}"; do
    case "$option" in
        --codex) DO_CODEX=1 ;;
        --firefox-maths) DO_FIREFOX_MATHS=1 ;;
        --firefox-personal) DO_FIREFOX_PERSONAL=1 ;;
        --fontconfig) DO_FONTCONFIG=1 ;;
        --neovim) DO_NEOVIM=1 ;;
        --user-dirs) DO_USER_DIRS=1 ;;
    esac
done

# Logging
log_info()    { printf "\033[1;34m[INFO]\033[0m %s\n" "$@"; }
log_warn()    { printf "\033[1;33m[WARN]\033[0m %s\n" "$@"; }
log_error()   { printf "\033[1;31m[ERROR]\033[0m %s\n" "$@"; }
log_success() { printf "\033[1;32m[SUCCESS]\033[0m %s\n" "$@"; }

# =============================================================================
# SECTION 01: Sanity check
# =============================================================================

if [[ ! -d "$DOTFILES_DIR" ]] && (( ! CLEAN )); then
    log_error "DOTFILES_DIR does not exist: $DOTFILES_DIR"
    exit 1
fi
DOTFILES_REAL_DIR=$(realpath -m -- "$DOTFILES_DIR")
SCRIPT_REAL_DIR=$(realpath -m -- "$SCRIPT_DIR")

log_info "Using DOTFILES_DIR=$DOTFILES_DIR"
log_info "Using XDG_CONFIG_HOME=$XDG_CONFIG_HOME"
if (( CLEAN )); then log_info 'Cleanup removes matching symlinks; backups and host-local files are preserved.'; fi

# =============================================================================
# SECTION 02: Basic shell dotfiles in $HOME
# =============================================================================

if \
    (( DO_CORE )) && \
    : \
; then
    link_file "$DOTFILES_DIR/bashrc"        "$HOME/.bashrc"        "bashrc"
    link_file "$DOTFILES_DIR/bash_profile"  "$HOME/.bash_profile"  "bash_profile"
    link_file "$DOTFILES_DIR/profile"       "$HOME/.profile"       "POSIX profile"

    link_file "$DOTFILES_DIR/tmux.conf"     "$HOME/.tmux.conf"     "tmux"
    link_file "$DOTFILES_DIR/vimrc"         "$HOME/.vimrc"         "vimrc"
    link_file "$DOTFILES_DIR/vim"           "$HOME/.vim"           ".vim runtime"
    link_file "$DOTFILES_DIR/config/ssh-agent.bash" "$XDG_CONFIG_HOME/ssh-agent.bash" "SSH agent refresh"
    link_file "$DOTFILES_DIR/config/nvm/shell.bash" "$XDG_CONFIG_HOME/nvm/shell.bash" "Node shell activation"
fi

if \
    (( DO_EXPERIMENTAL)) && \
    : \
; then
    # Optional: xinitrc
    if [ -f "$DOTFILES_DIR/xinitrc" ]; then
        link_file "$DOTFILES_DIR/xinitrc" "$HOME/.xinitrc" "xinitrc"
    fi
fi

# =============================================================================
# SECTION 03: Git config in XDG-compliant locations
#   ~/.config/git/config
#   ~/.config/git/ignore
# =============================================================================

if \
    (( DO_GIT )) && \
    : \
; then
    ensure_dir "$XDG_CONFIG_HOME"
    ensure_dir "$XDG_CONFIG_HOME/git"
    link_file "$DOTFILES_DIR/config/git/config"    "$XDG_CONFIG_HOME/git/config"    "git config (XDG)"
    link_file "$DOTFILES_DIR/config/git/ignore"    "$XDG_CONFIG_HOME/git/ignore"    "git ignore (XDG)"
    link_file "$DOTFILES_DIR/config/git/config_ox" "$XDG_CONFIG_HOME/git/config_ox" "git config for Oxford (XDG)"
fi

# =============================================================================
# SECTION 03A: Go config in XDG-compliant location
#   ~/.config/go/env.sh
# =============================================================================

if \
    (( DO_GO )) && \
    : \
; then
    ensure_dir "$XDG_CONFIG_HOME"
    ensure_dir "$XDG_CONFIG_HOME/go"
    link_file "$DOTFILES_DIR/config/go/env.sh" \
              "$XDG_CONFIG_HOME/go/env.sh" \
              "Go toolchain env (XDG)"
fi

# =============================================================================
# SECTION 03B: Local Codex profile merged with shared defaults
# =============================================================================

if (( DO_CODEX )); then
    sync_codex_profile
fi

# =============================================================================
# SECTION 04: XDG configs under ~/.config
# =============================================================================

if (( DO_FIREFOX_MATHS )); then
    link_firefox_styles maths
fi

if (( DO_FIREFOX_PERSONAL )); then
    link_firefox_styles personal
fi

if (( DO_FONTCONFIG )); then
    ensure_dir "$XDG_CONFIG_HOME/fontconfig"
    link_file "$DOTFILES_DIR/config/fontconfig/fonts.conf" "$XDG_CONFIG_HOME/fontconfig/fonts.conf" "fontconfig"
fi

if (( DO_USER_DIRS )); then
    ensure_dir "$XDG_CONFIG_HOME"
    link_file "$DOTFILES_DIR/config/user-dirs.dirs" "$XDG_CONFIG_HOME/user-dirs.dirs" "user directories"
    link_file "$DOTFILES_DIR/config/user-dirs.conf" "$XDG_CONFIG_HOME/user-dirs.conf" "user directories policy"
fi

if \
    (( DO_GUI )) && \
    : \
; then
    # Xresources (for dwm/st/dmenu etc.)
    ensure_dir "$XDG_CONFIG_HOME/X11"
    link_file "$DOTFILES_DIR/config/X11/Xresources" \
              "$XDG_CONFIG_HOME/X11/Xresources" \
              "Xresources"

    # GTK themes
    ensure_dir "$XDG_CONFIG_HOME/gtk-3.0"
    ensure_dir "$XDG_CONFIG_HOME/gtk-4.0"
    link_file "$DOTFILES_DIR/config/gtk-3.0/settings.ini" \
              "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" \
              "GTK 3 settings"
    link_file "$DOTFILES_DIR/config/gtk-4.0/settings.ini" \
              "$XDG_CONFIG_HOME/gtk-4.0/settings.ini" \
              "GTK 4 settings"

    # Zathura
    ensure_dir "$XDG_CONFIG_HOME/zathura"
    link_file "$DOTFILES_DIR/config/zathura/zathurarc" \
              "$XDG_CONFIG_HOME/zathura/zathurarc" \
              "zathura config"
fi


if \
    (( DO_FZF )) && \
    : \
; then
    # fzf config (bash integration)
    link_file "$DOTFILES_DIR/config/fzf.bash" \
              "$XDG_CONFIG_HOME/fzf.bash" \
              "fzf bash integration"
fi

if \
    (( DO_NEOVIM )) && \
    : \
; then
    if [[ -d "${NVIM_CONFIG_SOURCE:-$DOTFILES_DIR/config/nvim}" ]] || (( CLEAN )); then
        ensure_dir "$XDG_CONFIG_HOME"
        link_file "${NVIM_CONFIG_SOURCE:-$DOTFILES_DIR/config/nvim}" \
                  "${NVIM_CONFIG_TARGET:-$XDG_CONFIG_HOME/nvim}" \
                  "Neovim config (XDG)"
    fi
fi

if \
    (( DO_VIFM )) && \
    : \
; then
    # Vifm
    ensure_dir "$XDG_CONFIG_HOME/vifm"
    link_file "$DOTFILES_DIR/config/vifm/vifmrc" \
              "$XDG_CONFIG_HOME/vifm/vifmrc" \
              "vifmrc"
fi

if \
    (( DO_SCI )) && \
    : \
; then
    # Scientific & TeXLive env helpers (if you use them via .profile/.bashrc)
    if [[ -f "$DOTFILES_DIR/config/scientific-env.sh" ]] || (( CLEAN )); then
        link_file "$DOTFILES_DIR/config/scientific-env.sh" \
                  "$XDG_CONFIG_HOME/scientific-env.sh" \
                  "scientific env"
    fi
fi

if \
    (( DO_TEX )) && \
    : \
; then
    if [[ -f "$DOTFILES_DIR/config/texlive-env.sh" ]] || (( CLEAN )); then
        link_file "$DOTFILES_DIR/config/texlive-env.sh" \
                  "$XDG_CONFIG_HOME/texlive-env.sh" \
                  "texlive env"
    fi
fi

if \
    (( DO_NPM )) && \
    : \
; then
    if [[ -f "$DOTFILES_DIR/config/npm/npmrc" ]] || (( CLEAN )); then
        link_file "$DOTFILES_DIR/config/npm/npmrc" \
                  "$XDG_CONFIG_HOME/npmrc" \
                  "npmrc"
    fi
fi

if \
    (( DO_LEAF)) && \
    : \
; then
    # leaf
    ensure_dir "$XDG_CONFIG_HOME/leaf"
    link_file "$DOTFILES_DIR/config/leaf/config.toml" \
              "$XDG_CONFIG_HOME/leaf/config.toml" \
              "leaf"
fi

# =============================================================================
# SECTION 05: SSH / GnuPG (permissions matter)
# =============================================================================

if \
    (( DO_SSH )) && \
    : \
; then
    # SSH
    ensure_dir "$HOME/.ssh"
    set_directory_permissions 700 "$HOME/.ssh"

    if [[ -f "$DOTFILES_DIR/ssh/config" ]] || (( CLEAN )); then
        link_file "$DOTFILES_DIR/ssh/config" "$HOME/.ssh/config" "ssh config"
        # The destination is a repository symlink; never chmod through it.
    fi
fi

if \
    (( DO_GPG )) && \
    : \
; then
    # GPG agent
    ensure_dir "$HOME/.gnupg"
    set_directory_permissions 700 "$HOME/.gnupg"

    if [[ -f "$DOTFILES_DIR/gnupg/gpg-agent.conf" ]] || (( CLEAN )); then
        link_file "$DOTFILES_DIR/gnupg/gpg-agent.conf" \
                  "$HOME/.gnupg/gpg-agent.conf" \
                  "gpg-agent.conf"
    fi
fi

# =============================================================================
# SECTION 06: User scripts and launchers -> ~/.local/bin
# =============================================================================

if \
    (( DO_USER )) && \
    : \
; then
    ensure_dir "$HOME/.local/bin"

    link_directory_entries "$DOTFILES_DIR/scripts" "$HOME/.local/bin" "user script" 1
fi

# =============================================================================
# SECTION 07: Wolfram: *merge* into ~/.Wolfram, don’t clobber the whole dir
# =============================================================================

if \
    (( DO_WOLFRAM)) && \
    { [[ -d "$DOTFILES_DIR/Wolfram" ]] || (( CLEAN )); } && \
    : \
; then
    ensure_dir "$HOME/.Wolfram"

    # Kernel/init.m
    if [[ -f "$DOTFILES_DIR/Wolfram/Kernel/init.m" ]] || (( CLEAN )); then
        ensure_dir "$HOME/.Wolfram/Kernel"
        link_file "$DOTFILES_DIR/Wolfram/Kernel/init.m" \
                  "$HOME/.Wolfram/Kernel/init.m" \
                  "Wolfram Kernel init.m"
    fi

    # Applications/* -> ~/.Wolfram/Applications/*
    link_directory_entries "$DOTFILES_DIR/Wolfram/Applications" "$HOME/.Wolfram/Applications" "Wolfram application"
fi

# =============================================================================
# SECTION 08: Templates
# =============================================================================

if \
    (( DO_TEMPLATES )) && \
    { [[ -d "$DOTFILES_DIR/templates" ]] || (( CLEAN )); } && \
    : \
; then
    ensure_dir "$HOME/dev"
    ensure_dir "$HOME/dev/templates"

    # LaTeX note templates for ZK workflow
    if [[ -d "$DOTFILES_DIR/templates/latex" ]] || (( CLEAN )); then
        link_file "$DOTFILES_DIR/templates/latex" \
                  "$HOME/dev/templates/latex" \
                  "LaTeX templates (ZK)"
    else
        log_warn "No LaTeX templates found at: $DOTFILES_DIR/templates/latex"
    fi
fi

# =============================================================================
# SECTION 09: Krita 
# =============================================================================

if \
    (( DO_KRITA)) && \
    : \
; then

	#========================================
	# Krita (configs in ~/.config, resources in ~/.local/share)
	#   - Symlink config files
	#   - *Merge* paintoppresets into ~/.local/share/krita/paintoppresets
	#========================================

	# Config files -> ~/.config
	# (These are plain files; linking is typically fine. kritadisplayrc may be machine-dependent.)
	if [ -f "$DOTFILES_DIR/dotfiles-private/kritarc" ] || \
	   [ -f "$DOTFILES_DIR/config/kritashortcutsrc" ] || \
	   [ -f "$DOTFILES_DIR/config/kritadisplayrc" ] || (( CLEAN )); then

		ensure_dir "$XDG_CONFIG_HOME"

		if [[ -f "$DOTFILES_DIR/dotfiles-private/kritarc" ]] || (( CLEAN )); then
			link_file "$DOTFILES_DIR/dotfiles-private/kritarc" \
					  "$XDG_CONFIG_HOME/kritarc" \
					  "Krita config"
		fi

		if [[ -f "$DOTFILES_DIR/config/kritashortcutsrc" ]] || (( CLEAN )); then
			link_file "$DOTFILES_DIR/config/kritashortcutsrc" \
					  "$XDG_CONFIG_HOME/kritashortcutsrc" \
					  "Krita shortcuts"
		fi

		if [[ -f "$DOTFILES_DIR/config/kritadisplayrc" ]] || (( CLEAN )); then
			link_file "$DOTFILES_DIR/config/kritadisplayrc" \
					  "$XDG_CONFIG_HOME/kritadisplayrc" \
					  "Krita display"
		fi
	fi

	# Presets/resources -> ~/.local/share/krita (merge individual files)
	link_directory_entries "$DOTFILES_DIR/krita/paintoppresets" "$HOME/.local/share/krita/paintoppresets" "Krita paintop preset"
fi


# =============================================================================
# OUTRO
# =============================================================================

log_info "All dotfile symlinks processed."
