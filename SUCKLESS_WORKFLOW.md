# Maintaining the custom suckless tools

Sources live in `${SRC_DIR:-$HOME/soft}/{dwm,dmenu,st,slstatus,slock}`.
Each repository keeps your customizations on `main` and the original suckless
repository as `upstream`. Add your private hosted repository as `origin` when ready.

Bootstrap builds the commits in `config/suckless.lock` from fresh snapshots under
`$XDG_CACHE_HOME/bootstrap/build/suckless`. It does not apply patches, merge upstream,
rewrite remotes, or edit your source checkout. A URL of `-` means the repository
must already exist locally. Keep these repositories backed up until they are hosted.

## Change a feature or configuration

Edit `config.def.h` for defaults, or the relevant source files. `config.h` is
generated and ignored. Shared fonts and colors can still be managed in Xresources.
Starting from a clean `main`, use a branch and commit each feature or fix separately:

```bash
cd ~/soft/dmenu                     # replace dmenu with the tool you want
git switch main
git switch -c feature/my-change
# Edit files; optionally git apply /path/to/a/new.patch once.
git add config.def.h dmenu.c        # stage only files you intentionally changed
git commit
~/dotfiles/scripts/suckless build dmenu
```

Run the binary from the printed build directory to check the changed behavior.
Then merge the checked branch into `main` with `git merge --ff-only feature/my-change`.

## Incorporate upstream changes

Start with committed work. If `origin` is configured, first synchronize `main`
using `git pull --ff-only origin main`. Choose a fresh update branch name:

```bash
cd ~/soft/dmenu
git switch main
git fetch upstream --tags
git switch -c update/upstream-2026-10
git merge upstream/master           # or choose an upstream release tag
```

If there are conflicts, edit the affected files, `git add` them, and run
`git merge --continue`. Use `git merge --abort` to abandon an unfinished merge.
Git remembers conflict resolutions through `rerere`; review any reused changes.

```bash
~/dotfiles/scripts/suckless build dmenu
# Check the binary in the printed directory, then:
git switch main
git merge --ff-only update/upstream-2026-10
# If origin exists: git push origin main
```

Check dwm in a separate X session and check slock locking/unlocking before replacing
your normal binaries. Compilation alone does not check these behaviors.

GTK tests in Xephyr must also use a private `XDG_RUNTIME_DIR`, created before
starting `dbus-run-session`. Once the test display is known, update that private
bus's activation environment with `dbus-update-activation-environment DISPLAY
XDG_RUNTIME_DIR` (without `--systemd`). Otherwise D-Bus-activated accessibility
services can inherit the desktop display and runtime directory, reuse its AT-SPI
socket, and remove that socket when the test exits. Keep those test services off
the normal desktop's runtime directory even when the X server is separate.

## Record and install the checked version

```bash
~/dotfiles/scripts/suckless pin dmenu
cd ~/dotfiles
git diff -- config/suckless.lock
./bootstrap.sh nothing --only dwm   # installs all five tools and their integration
```

`pin` requires a clean `main`, builds its committed snapshot, and updates only that
tool's lock entry. Commit the changed lock file with your dotfiles changes.
Bootstrap installs to `/usr/local` using sudo, matching the existing desktop setup.
After starting a dwm build with restartsig support, Alt+Ctrl+Shift+Q loads the
newly installed binary while keeping applications open. The first installation
of restart support requires one logout/login before that shortcut is available.
The tag-preserving build saves each window's tags and monitor automatically,
including assignments to multiple tags. Future restarts restore these assignments.
The first restart from an older build without preservation can still reset tags
once; arrange the windows again after that upgrade. Each monitor's current and
previous tag views and every tag's layout pair, master width and master count
are saved before a restart and restored on the next start. The first upgrade from
monitor-only layout preservation imports that monitor's layout into tag 1;
other tags start from configured defaults. A fresh login uses configured defaults.
Window order can still change. This does not restore applications after logout
or reboot. Run
`xprop _NET_CLIENT_INFO` and click a window to inspect its saved tag bitmask and
monitor number.
Explicit centeredmaster side preferences also survive restarts and follow each
window across tags and monitors. Window order, including which window becomes
master, can still change on restart.
Bootstrap keeps the maintained source
repositories in place; it no longer provides a `wipe-suckless` component.

## SSH agent in dwm

The session launcher runs `ssh-agent dwm`, so each desktop login starts an
OpenSSH agent shared by terminals and other programs launched from dwm. The agent
exits when the session ends. ThinkPad Bash startup preserves the inherited agent;
`ssh_agent_start` is no longer needed after logging in to dwm.

The agent starts empty. Add keys once per session, for example:

```bash
ssh-add ~/.ssh/oxford_math
```

To install only an updated session launcher from this repository, run:

```bash
sudo install -m 0755 config/suckless/dwm-session /usr/local/bin/dwm-session
```

Log out and back in to use the updated launcher. Restarting dwm alone keeps the
current session environment.

Before starting dwm, the session runs `monitor arrange` once if the helper is
available. This places already-active external outputs above the laptop without
changing modes or enabling disabled outputs. An arrangement failure is logged and
login continues with the existing layout. Install launcher changes with the
command above; rebuilding dwm alone does not update the launcher.

## Keyboard layouts and tmux

Super+Space switches between English and Russian. Caps Lock emits F2, and
Shift+Caps Lock toggles capitalization. `tmux.conf` uses F2 as its prefix. Press
and release Caps Lock, then press the command key. Physical F2 also works, and
Ctrl+b remains available as a secondary prefix. Press Caps Lock twice to send F2 to an application
or an inner tmux session; Ctrl+b twice sends a literal Ctrl+b.

| After the prefix | Action |
| --- | --- |
| h / j / k / l | Focus the left / lower / upper / right pane |
| H / J / K / L | Resize toward that direction by five cells; keys can repeat |
| \| | Split into left and right panes, keeping the working directory |
| - | Split into upper and lower panes, keeping the working directory |
| Tab | Return to the previous tmux window |
| { / } | Swap with the previous / next pane in pane order |
| z | Toggle pane zoom |
| Space | Cycle pane layouts |
| ; | Return to the previous pane |
| ! | Move the pane into its own window |

Install the updated session launcher with the command above for future logins.
Reload tmux with `tmux source-file ~/.tmux.conf` (or prefix+r). On remote machines,
load the same tmux configuration; the keyboard mapping belongs on the local X
desktop and needs no X11 forwarding.

### Copy text from one tmux pane

The configuration uses tmux 3.2 or later. Drag with the left mouse button inside
a pane, without Shift, then release to copy. tmux keeps the selection within that
pane even when other panes are beside it. Scrolling up enters that pane's history.
An application that handles mouse input, such as Vim, can handle the drag itself;
use prefix+`[` first to select its displayed text with tmux.

For keyboard selection, press prefix+`[` to enter copy mode in the current pane:

| In copy mode | Action |
| --- | --- |
| h / j / k / l, arrows | Move the cursor |
| Ctrl+u / Ctrl+d | Move up / down half a page |
| ? then text, Enter | Search backward; n repeats the search |
| v or Space | Start a character selection |
| V | Select whole lines |
| Ctrl+v | Toggle rectangular selection |
| y or Enter | Copy the selection and leave copy mode |
| q | Leave copy mode without copying |

Paste into another tmux pane with prefix+`]`. Paste into laptop applications with
their normal paste shortcut, such as Ctrl+v, or Ctrl+Shift+v in st. If you want st's
own mouse selection instead, prefix+`z` zooms the pane; Shift+drag then selects in
st. Prefix+`z` restores the layout. Shift+drag bypasses tmux's pane boundaries, so
zoom first when panes are side by side.

Copies are sent to the laptop terminal using OSC 52, which works over ordinary
SSH without X11 forwarding. tmux advertises this capability for `st*` terminals.
On the **laptop**, st must have `int allowwindowops = 1;` in its maintained
`config.def.h`; upstream defaults to `0`. If needed, change this setting and
rebuild/install st using the source workflow above, then open a new terminal.
The remote machine does not need st installed.

When `DISPLAY` is set and `xsel` is installed on the remote machine, the copy also
runs `xsel --input --clipboard`. With `ssh -X` or `ssh -Y`, this updates the laptop's
X CLIPBOARD even if st's OSC 52 support is disabled. With a remote desktop's own
`DISPLAY`, it updates that desktop's clipboard instead. The tmux paste buffer is
kept in either case. Reattach from the current SSH connection after reconnecting
so tmux refreshes its forwarded display environment.

After updating the remote checkout, apply the configuration to the running server:

```bash
tmux source-file ~/dotfiles/tmux.conf
```

If OSC 52 still does not work after enabling it in st, detach and reattach to
refresh tmux's cached terminal capabilities. Check `tmux info` inside the session:
`Ms` must show a string rather than `[missing]`. To test the terminal side from
the laptop shell outside tmux, run the following, then paste into a laptop app:

```bash
printf '\033]52;c;dG11eCBjbGlwYm9hcmQgdGVzdA==\007'
```

It should paste `tmux clipboard test`. See the
[tmux clipboard guide](https://github.com/tmux/tmux/wiki/Clipboard) and
[st defaults](https://git.suckless.org/st/file/config.def.h.html) for the upstream
settings.

## Firefox profiles in dwm

Alt+Ctrl+P runs `ff-personal --new-tab about:newtab`; Alt+Ctrl+M runs
`ff-maths --new-tab about:newtab`. Each shortcut opens a tab in that profile's
window, starting the profile if needed. The helpers live in `dotfiles/scripts/`
and are linked into `~/.local/bin` by `makesymlinks.sh desktop` (or `server`).

## Per-tag layouts in dwm

Alt+Shift+M runs `monitor toggle` from `~/.local/bin`: it disables external outputs
if any are active, otherwise enables a connected external monitor above the laptop.
The helper configures external outputs only, using the laptop as a placement reference.
Alt+M still selects monocle. The helper comes from `dotfiles/scripts/monitor` and
is linked by `makesymlinks.sh` with the other user scripts. Disabling an output
moves its windows to a remaining monitor; reconnecting does not move them back.

Focus the monitor, select a tag, and choose a layout. For example, on the wide monitor:

- Alt+1, then Alt+U: centeredmaster on tag 1.
- Alt+2, then Alt+T: normal tiling on tag 2.
- Alt+3, then Alt+M: monocle on tag 3.

Each tag on each monitor remembers its own layout, previous layout (Alt+Space),
master width (Alt+H / Alt+L), and master count (Alt+I / Alt+D). These settings and
the current/previous tag views survive dwm restarts. Bar visibility is shared
across tags on each monitor.

For combined tag views, the first-selected tag controls the layout and receives
layout/master-setting changes. If removed from the view, the first remaining tag
in bar order takes control. The all-tags view has separate settings.

## Use centered master in dwm

After installing the new build, press Alt+Ctrl+Shift+Q to restart dwm, then focus
the wide monitor and press Alt+U (`|M|`). Focus Vim and press Alt+Return to make
it the master window. With side windows, the master occupies the middle half of
the screen; other windows initially alternate between the side stacks. Empty side
columns keep their space so the master stays centered, including with two windows.
Alt+H / Alt+L adjust the master width, and Alt+I / Alt+D adjust the number of
master windows. Alt+T selects normal tiling on the current tag. Each monitor/tag
keeps its own layout selection across dwm restarts. If you edit `layouts[]`, keep
its symbols unique: saved layouts are identified by symbol, so reordering the array
is safe, while removed or renamed entries fall back to defaults.

In centeredmaster, Alt+K cycles through master windows, the entire right column
from top to bottom, then the entire left column from top to bottom, and wraps
back to master. Alt+J follows the reverse order. Floating windows follow the tiled
columns. Other layouts retain their existing Alt+J / Alt+K bindings.

Alt+Ctrl+Return focuses the existing first master on the current monitor without
changing the window arrangement. It works in tiled layouts with at least one
master and respects fullscreen focus locking. Alt+Return promotes the focused
window into the master area.

Alt+Ctrl+Left / Alt+Ctrl+Right send the focused side window to the left / right
column. Each transfer retains the master and the other windows' column
assignments, allowing unequal side counts. These commands act on tiled side
windows in centeredmaster and protect all master windows. The window's side
preference survives restarts; windows without a preference use the original
alternating assignment.

For a dwm-only installation, run `scripts/suckless pin dwm`, then
`sudo make -C /path/to/printed/build/directory install` using the build directory
printed by that command. See `~/soft/dwm/README.local.md` for patch provenance.

## Add the private remotes later

Create an empty hosted repository per tool, then run in each local repository:

```bash
git remote add origin YOUR_PRIVATE_REPOSITORY_URL
git push -u origin main
git push origin --tags
~/dotfiles/scripts/suckless pin dmenu # use the matching tool name
```

Pinning records `origin`'s URL after verifying that `origin/main` contains the
commit. Bootstrap can then clone it on new machines with Git authentication already
configured. Repository URLs must not contain credentials.

## Migration on 13 October 2026

The installed dmenu, st, slstatus, and slock binaries matched `~/soft` byte for byte.
The installed dwm matched `~/.local/src/dwm`; `~/soft/dwm` has newer upstream source
and newer Zoom rules in `config.def.h`. Those current rules are retained.
The migration left the installed binaries in place.
Pre-migration backups are under `~/.local/state/suckless/migration/`.
Each repository has a `local-migration-2026-10-13` tag for its imported version.

The obsolete `~/.local/src/{dwm,dmenu,st,slstatus,slock,dwm-test}` trees were
subsequently removed after archiving their complete Git and working-tree state to
`~/.local/state/suckless/retired-sources/20261013T152945Z/legacy-suckless.tar.gz`.
The archive includes the staged experimental changes from `dwm-test`. Extract it
into a temporary directory if you need to inspect or recover an older version.
