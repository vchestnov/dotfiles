# dotfiles

Personal dotfiles and bootstrap scripts for a minimal, keyboard-driven Linux environment.

This repository contains configuration files and helper scripts I use to set up and maintain my Linux systems in a reproducible and mostly distribution-agnostic way.

## Overview

The repo is centered around two ideas:

- **Bootstrap once, refine later** — bring a fresh system into a usable state quickly.
- **Minimal but practical** — favor small, composable tools and explicit configuration.

Most of the setup is shell-driven and designed to be readable, hackable, and easy to adapt.

## Structure

- `bootstrap.sh`  
  Installs packages, builds selected software from source, and applies system-level and user-level configuration.  
  Intended to be run on a fresh or semi-fresh system.

- `makesymlinks.sh`  
  Links configuration into `$HOME` and synchronizes writable Codex profiles from shared defaults.

- `config/`, `dotfiles/`, etc.  
  Application-specific configuration (window manager, terminal, editor, CLI tools).

The exact layout may evolve, but the goal is to keep responsibilities clearly separated.

## Usage

Clone the repository somewhere convenient, for example:

```sh
git clone https://github.com/vchestnov/dotfiles.git ~/dotfiles
cd ~/dotfiles
```

Create symlinks:

```sh
./makesymlinks.sh
```

Use `./makesymlinks.sh server` for server configuration. Inspect either profile
without changing files or permissions with `--dry`.

Remove matching repository symlinks for a profile with `--clean`, for example:

```sh
./makesymlinks.sh desktop --clean --dry
./makesymlinks.sh desktop --clean
./makesymlinks.sh server
```

Cleanup preserves regular files, custom symlinks, directories, backups, and
host-local Codex settings. It removes matching links from earlier runs too;
it does not restore backups or identify which run created a link. Choose the
profile and optional link flags whose configuration you want to remove.

Inspect the resolved desktop plan, then apply it:

```sh
./bootstrap.sh desktop --dry-run
./bootstrap.sh desktop
```

The bootstrap prints the complete component plan and asks once before applying it.
The `server` profile never selects components that require sudo; `nothing` is an
empty base for targeted runs; `test` selects the maintained suckless bundle.
Email setup is included in `desktop` and is opt-in on `server` with `--enable email`.

Useful controls:

```sh
./bootstrap.sh --list
./bootstrap.sh server --dry-run
./bootstrap.sh nothing --only go,git-lfs
./bootstrap.sh desktop --skip tex,email
./bootstrap.sh desktop --enable desktop-apps
```

Bulky application groups (`krita`, `messengers`, and `media`) are optional.
Potentially destructive operations are never profile defaults. They must be
selected explicitly, for example `--enable reset-user-dirs`; combining them with
`--yes` also requires `--allow-risky`.

`makesymlinks.sh` owns distribution and backup of Git-backed configuration.
`bootstrap.sh` invokes it from the current checkout and does not clone or reset
the dotfiles repository.

Installation recipes are under `bootstrap/installers/`. To add software, register
its installer once in `bootstrap/components.sh`; see
[Maintaining bootstrap](bootstrap/README.md) for the template, profiles, and validation.

Tool guides cover [terminal email](EMAIL_SETUP.md), [Vim LSP](LSP_CHEATSHEET.md),
[Telescope](config/nvim/TELESCOPE.md), and the
[Wolfram Tree-sitter integration](config/nvim/WOLFRAM_TREESITTER_NOTES.md).

`v` and the editor integrations use Neovim. Its first launch installs the
plugins and Tree-sitter parsers. Use `vim` to open the Vim profile. Both editors
can pair Zathura with `:TexView`. Zathura's `/` and `?` regex search uses Vim.

Validate profile resolution and safety rules without installing anything:

```sh
bash tests/bootstrap_cli.sh
```

### Mathematica terminal editing

The desktop and server profiles link `math-tui` into `~/.local/bin`. Run it
in a terminal or use `:ReplV math-tui` in Vim or Neovim. You can also run
`./scripts/math-tui` from this checkout or pass its absolute path to `:ReplV`.

- **Tab** completes built-ins, session variables, and symbols from loaded
  packages. Exact and prefix matches come first, and accepted completions
  gain a boost that decays over time. If there is no prefix match, Tab tries
  fuzzy matching, so `LP3` can find `ListPlot3D`.
- The drop-down shows the selected symbol's context and a usage hint when
  available. Use Tab, Shift-Tab, or the arrow keys to cycle. Enter accepts the
  selection, and Esc restores the draft. Short terminal splits show one row.
- **Tab inside a function call** also suggests options for common built-ins.
  For example, complete `PlotSty` to `PlotStyle ->` inside `Plot[...]`.
- **Tab inside `Get["…"]`** completes paths using the kernel's working
  directory and ordered `$Path`. An explicit `./` or `../` uses the working
  directory. When a filename exists in several search roots, choosing a later
  copy inserts its absolute path.
- **Tab inside `Needs["…"]`** suggests loadable package contexts from
  `$Path` and the local paclet registry, including entries from kernel startup.
- **Ctrl-R** searches native command history. Type a substring and press
  Ctrl-R again for an older match. Enter brings the match into the editor,
  and Esc returns to the original draft.
- The prompt highlights matching brackets, system symbols, numbers, strings,
  and comments. Set `NO_COLOR=1` for plain input.

The hooks are enabled for the tested Linux x86-64 Mathematica 14.3 and 15.0
terminal libraries. Each library fingerprint selects its verified input-buffer
layout and its own cache. Other builds start plain `math` with a diagnostic.
The first launch uses a C++20 compiler to build the hooks. The shared cache in
`${XDG_CACHE_HOME:-$HOME/.cache}/math-tui` holds the hooks, system symbols,
built-in options, and usage hints. A background worker prepares built-in
hints from Wolfram's installed reference catalog. Hints for symbols already
loaded when the kernel starts are saved during idle time and reused while
their help text matches. Packages added to `$Path` are discoverable through
`Needs` completion, and their symbols become available after loading them.
The completion usage file under
`${XDG_STATE_HOME:-$HOME/.local/state}/math-tui` stores qualified names and
their usage weights. Each kernel keeps its own symbol index, working directory,
and search path. A `$Post` hook refreshes them after evaluation and chains the
setting in effect at startup. Assigning a new `$Post` during the session
replaces that hook.

### AMFlow 2.0

AMFlow is included in the scientific components and can also be updated on its own:

```sh
./bootstrap.sh nothing --only amflow --dry-run
./bootstrap.sh nothing --only amflow
```

The installer builds the native solver and WSTP link in the cache and backs up
replaced executables. Local Git excludes keep those binaries and backups from
blocking later upgrades; source edits, reducer settings, and calculation results
are preserved. See [AMFlow installation details](bootstrap/README.md#amflow-20)
for dependencies, WSTP detection, and validation limits.

### Shared Codex CLI preferences

See the [Codex permissions and unattended work reference](cheatsheets/cli/codex.md)
(`cht codex`) for approval boundaries, automatic review, and overnight task examples.

The `desktop` and `server` configuration profiles merge the shared
[Codex defaults](config/codex/dotfiles.config.toml) into a regular local file at
`${CODEX_HOME:-$HOME/.codex}/dotfiles.config.toml`. Codex saves settings and project
trust into its active profile, so this file must stay outside Git. To synchronize
just Codex configuration, preview and apply it from this checkout:

```sh
DOTFILES_DIR="$PWD" ./makesymlinks.sh --dry nothing --codex
DOTFILES_DIR="$PWD" ./makesymlinks.sh nothing --codex
command codex --profile dotfiles
```

The shared `bashrc` aliases `codex` to `codex --profile dotfiles`. Open a new
Bash terminal or run `source ~/.bashrc`, then launch with just `codex`.
Use `command codex` to bypass the alias, for example to select another profile.

After transferring repository changes to the server, use the same commands there,
or run `./makesymlinks.sh server` as part of the normal server configuration setup.
The sync requires Python 3.11+ and preserves changed profiles as timestamped
`.bak` copies. Existing profile symlinks are migrated to regular local files;
their contents, including trust records, are preserved. Backups contain the old
contents rather than another link into the repository.
Use a current Codex CLI; separate profile files require version 0.134.0 or later
(see [Codex profiles](https://learn.chatgpt.com/docs/config-file/config-advanced#profiles)).

The shared defaults contain model and reasoning preferences, status line, dense
session picker, status colors, and `Alt-V` / `F1` key bindings. Edit this repository
file to change shared preferences, then transfer and synchronize it on each machine.
The local `.dotfiles-profile-defaults.toml` snapshot records the last shared defaults:
later syncs update or remove defaults that are still unchanged locally. Local
overrides and deletions are preserved, including when the shared value also changes.
On the first sync, existing local settings take precedence. Project trust is never
distributed from the shared template to a new profile.

Changes saved through Codex stay local. Copy only preferences you want to share
back into the repository template. The selected profile overrides matching base
settings; project configuration and explicit CLI flags can override the profile.

In workspace-write mode, the shared profile allows Mathematica's `RunProcess`
to write under `~/.Wolfram/ApplicationData/ProcessLink/Streams`. Codex resolves
`~/` against the home directory on the machine running the tests. If a machine
already has a custom writable roots list, include the Wolfram entry alongside
its existing paths in the local `dotfiles.config.toml`.

An open chat keeps its active sandbox. Codex 0.174 can also restore the saved
writable roots when resuming. To update an older chat, let its current turn
finish, quit that Codex client, and resume the chat with `--add-dir`.

```sh
command codex resume --profile dotfiles \
  --add-dir "$HOME/.Wolfram/ApplicationData/ProcessLink/Streams" SESSION_ID
```

Run `/status` in the resumed chat to check the active writable roots.

Each machine keeps its own `config.toml`, writable `dotfiles.config.toml`, defaults
snapshot, project trust records, login credentials, rules, sessions, history,
caches, and other runtime state. `~/.codex` stays local. Log in separately on each machine.
The `nothing` and `test` link profiles leave Codex alone unless `--codex` is given.

Repository-local agent skills are backed up under `.agents/skills`, with source
metadata in `skills-lock.json`.

### Resume Codex sessions across accounts

[`codex-resume`](scripts/codex-resume) lists saved interactive sessions across
ChatGPT accounts and providers, then opens an `fzf` picker showing their update
time, title, and directory. It resumes the selected UUID in its original directory
using the `dotfiles` profile. The existing `codex` alias stays unchanged.

```sh
./scripts/codex-resume                   # Current directory, across accounts
./scripts/codex-resume --all             # Every directory
./scripts/codex-resume --all --query math
./scripts/codex-resume --all --list      # Print metadata; do not open a session
./scripts/codex-resume --all --dry-run   # Pick and inspect the launch command
./scripts/codex-resume --profile personal
```

The helper needs Python 3, `fzf`, and a running local Codex app-server with
`app-server proxy` and `thread/list` support (tested with Codex 0.170.0). If the
daemon is stopped, start it explicitly with `command codex app-server daemon start`.
`CODEX_HOME` is inherited normally; `--no-profile` uses the base configuration.
Listing works without `fzf`. Escape cancels the picker.

Only `initialize` and `thread/list` API requests are used to discover sessions;
the helper does not edit history, account ownership, configuration, or login files.
Codex's own checks still apply when resuming. The standard user-script linking in
`makesymlinks.sh` installs the command for desktop and server setups. Run the
offline checks with `python3 tests/codex_resume.py`.

### npm global installs and Codex updates

The shared Node shell configuration uses nvm when installed. Without nvm, it
exports `NPM_CONFIG_PREFIX="$HOME/.local"`, including to npm processes started by
Codex. Global installs then use a user-owned directory on desktop and server.
The npm config file keeps `prefix` unset because nvm rejects that setting.

After syncing this checkout, reload the helper in an existing shell and update:

```sh
source "${XDG_CONFIG_HOME:-$HOME/.config}/nvm/shell.bash"
npm config get prefix
npm install -g @openai/codex
```

The prefix should be `~/.local` with system Node, or the selected Node version's
directory under nvm. New Bash terminals load this helper automatically.

## Assumptions

* Ubuntu 24.04 for the desktop profile
* Bash 4 or newer
* A dependency-provisioned Linux host for the no-sudo server profile
* Comfort with terminal workflows
* Willingness to edit scripts rather than treat them as a black box

This repo reflects my preferences; it is not intended to be a universal solution.

## Philosophy

* Prefer plain shell over heavy frameworks
* Prefer explicit configuration over defaults
* Prefer reproducibility over convenience
* Prefer tools that compose well in the terminal

## Notes

- `ff-personal` and `ff-maths` launch the corresponding Firefox
  profiles from the terminal or dmenu. Extra arguments are passed to Firefox,
  for example `ff-maths --new-window https://arxiv.org`.
  The maintained dwm binds Alt+Ctrl+P to `ff-personal --new-tab about:newtab`
  and Alt+Ctrl+M to `ff-maths --new-tab about:newtab`.
  The launchers live in `scripts/`; `makesymlinks.sh desktop` (or `server`)
  links them into `~/.local/bin` with the other user scripts.
  They require Python 3 and resolve display names from Firefox's local profile
  metadata, supporting the newer profile manager and legacy `profiles.ini`.
  Profile directories and browser data stay outside Git. Snap, native, and XDG
  profile locations are searched; set `FIREFOX_PROFILE_ROOT` to the directory
  containing `profiles.ini` and/or `Profile Groups` to select one installation.
- `./makesymlinks.sh nothing --firefox-maths` links the styles in
  `config/firefox/maths/` into the existing `maths` Firefox profile.
  `userChrome.css` auto-hides the address bar and shows it while a tab notification
  is open, giving the notification its own row. `userContent.css` centers the
  visible New Tab shortcuts. `./makesymlinks.sh nothing --firefox-personal`
  links the same `userChrome.css` into the existing `personal` profile.
  Existing CSS files are backed up.
  Enable `toolkit.legacyUserProfileCustomizations.stylesheets` in that profile's
  `about:config`, then restart Firefox. Use `--dry` to inspect or `--clean` to
  remove the links. Browser profiles and their settings stay outside Git.
- `monitor on` detects the connected external screen and enables it above the
  laptop. It prefers `3440x1440`, then `1920x1080`, then the monitor's preferred
  mode. `monitor off` disables external outputs. All commands configure only
  external outputs; the laptop is used only as a positioning reference.
  `monitor toggle` turns external outputs off if any are active, otherwise on.
  `monitor status` (also the default command) shows connections and active modes.
  Use `monitor menu` for a dmenu chooser, or
  `monitor on --output HDMI-1 --mode 1920x1080` for an explicit override.
  With multiple external screens connected, `on` asks through dmenu unless
  `--output` is given. Add `--dry-run` to preview a layout command, and use
  `--internal NAME` if the laptop output cannot be detected automatically.
  Run it from an X11 session. `makesymlinks.sh` links the helper into
  `~/.local/bin` with the other user scripts; it can also be run directly as
  `./scripts/monitor`. Nothing runs automatically on cable connection.
  At login, the dwm session runs `monitor arrange` once to stack already-active
  external outputs above the laptop, preserving their modes and leaving disabled
  outputs alone. Run `monitor arrange` manually to reapply that positioning.
  Disabling or unplugging an active screen still moves its windows onto the
  remaining screen in dwm; reconnecting does not restore their former placement.
  The maintained dwm binds Alt+Shift+M to `monitor toggle`; Alt+M selects monocle.
- `toggle-monitor-grayscale` toggles all active screens using the Intel display
  driver's CTM through `xrandr`, without restarting a compositor. Use `on` or `off`
  to select a mode, and add an output such as `HDMI-1` to target one screen.
  `status` lists each screen; `--status` prints `grayscale` only when every
  selected screen is grayscale, otherwise `color`, for the editors' automatic sync.
  `trial --seconds 30` restores the original matrices after 30 seconds, or sooner
  with Enter, `q`, or Ctrl+C. `scripts/test-monitor-grayscale-ctm` defaults to this
  trial mode. Run these commands from an X11 session with CTM support; disable any
  old picom grayscale shader before switching. The previous implementation and
  its assets are backed up in [old/grayscale-picom/](old/grayscale-picom/).
- Vim and Neovim follow the display's CTM state automatically, using `monochrome` in
  grayscale with a subdued gutter and dark fold backgrounds. Returning to color
  restores the previous theme. `Space t g` (or `:GreyscaleToggle`) switches themes
  manually until the next display transition; `:GreyscaleSync` follows the
  display immediately. In Vim, install the theme with `:PlugInstall` if needed.
- In TeX buffers, `Space l v` (or `:TexView`) jumps Zathura to the
  cursor's location in the compiled PDF. Compile with `pdflatex -synctex=1 main.tex`
  (or `latexmk -pdf -synctex=1 main.tex`) first and recompile after edits so the
  PDF and source line numbers agree. The PDF defaults to the source basename.
  If that PDF is absent, the integration uses `synctex` to find a matching PDF
  in the source directory or its parents, stopping at the Git repository root.
  Included files can also specify `% !TeX root = ../main.tex` in their first 50 lines.
  For another output directory or filename, `:TexView build/main.pdf` remembers
  that PDF for the current buffer. Escape spaces in this command's path with `\ `.
  `Ctrl` + left-click on PDF text in Zathura jumps back to the source line in the
  editor session paired with the viewer. Vim uses `+clientserver` and Neovim
  uses a local RPC socket. Run `:TexView` in the session you want to pair.
  It also pairs already open windows for that PDF through `busctl` (provided by
  systemd on Ubuntu), so PDFs opened from the shell work after running `:TexView`.
  Older Zathura versions without the D-Bus `ExecuteCommand` method need the PDF
  window closed once and reopened with `:TexView`. The jump opens folds around
  the target line.
- [PDF code references](./vim/CODE_REFERENCES.md) — Ctrl + click on report code
  references to jump to the file and highlighted line range in your editor.
- [Zathura regexp search](./config/zathura/REGEX_SEARCH.md) — `/` and `?` accept
  Vim patterns such as `\<BP\>` or `\<\(BP\|GB\)\>`, with `n` / `N` navigation.
  The native literal search remains available under `g/` and `g?`.
- `vpn on`, `vpn off`, and `vpn toggle` control the on-demand Redshield WireGuard
  profile. `vpn status` reports activation; `vpn check` verifies representative
  IPv4/IPv6 routes, tests HTTPS traffic through the tunnel to Cloudflare, and shows
  the tunnel's DNS settings. IPv4 connectivity must work; unavailable IPv6 is
  reported separately, with its tested route still required to use the tunnel.
  `vpn --status` prints `VPN:on` or `VPN:off` for slstatus; activation alone does
  not verify traffic. The helper installs no kill switch. Changing the public
  source address can interrupt existing SSH connections.
  Keep the original configuration outside Git at
  `~/.config/vpn/redshield/Netherlands.conf` (directory mode 0700, file mode 0600).
  For initial setup, run
  `/usr/bin/python3 scripts/lib/redshield-import.py ~/.config/vpn/redshield/Netherlands.conf`
  from this checkout (`--dry-run` validates without changing anything).
  This requires `python3-gi` and `gir1.2-nm-1.0`, saves a NetworkManager profile
  named `redshield` with autoconnect disabled, restricts the downloaded file to
  mode 0600, and sets the default DNS route (`~.`) and priority 50 for
  systemd-resolved. Local network DNS domains remain available. Both IP
  families must have tunnel addresses and default routes. Existing profiles are
  preserved; wg-quick hooks and custom routing tables are refused. Keep the
  downloaded file and installed profile outside Git. NetworkManager stores the
  installed profile under `/etc/NetworkManager/system-connections/`.
  `makesymlinks.sh desktop` links the helper into `~/.local/bin`; run `vpn toggle`
  from dmenu, or bind it in the maintained dwm source using the suckless workflow.
- [FZF_SEARCH_CHEATSHEET.md](./FZF_SEARCH_CHEATSHEET.md) — quick reference for seeded `RG` search and fuzzy project-word picking
- [SSH_X11_FORWARDING_NOTES.md](./SSH_X11_FORWARDING_NOTES.md) — notes on recovering broken second-hop X forwarding in the SSH/tmux workflow
- [Offline CLI cheatsheets](./cheatsheets/README.md) — using and extending `cht`
- [Suckless maintenance](./SUCKLESS_WORKFLOW.md) — maintained repositories and pinned builds
- [Archived files](./old/README.md) — older scripts, configuration snapshots, patches, and research

If you find something useful here, feel free to borrow it. If something doesn’t fit your setup, delete it.
