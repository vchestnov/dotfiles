#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
python3 - "$repo_dir" <<'PY'
import hashlib
import os
from pathlib import Path
import shutil
import stat
import subprocess
import sys
import tempfile

script = Path(sys.argv[1]) / "makesymlinks.sh"
with tempfile.TemporaryDirectory(prefix="symlink-cli-") as temporary:
    root = Path(temporary)
    assets = root / "dotfiles with spaces"
    home = root / "home with spaces"
    home.mkdir()
    for relative in ("bashrc", "bash_profile", "profile", "tmux.conf", "vimrc",
                     "config/ssh-agent.bash", "config/nvm/shell.bash",
                     "config/git/config", "config/git/ignore", "config/git/config_ox",
                     "config/go/env.sh", "config/fontconfig/fonts.conf",
                     "config/X11/Xresources", "config/gtk-3.0/settings.ini",
                     "config/gtk-4.0/settings.ini", "config/zathura/zathurarc",
                     "config/fzf.bash", "config/vifm/vifmrc", "config/scientific-env.sh",
                     "config/texlive-env.sh", "config/npm/npmrc", "config/leaf/config.toml",
                     "ssh/config", "gnupg/gpg-agent.conf", "scripts/tool",
                     "Wolfram/Kernel/init.m", "config/kritashortcutsrc",
                     "config/kritadisplayrc", "krita/paintoppresets/pencil.kpp"):
        path = assets / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("fixture\n")
        path.chmod(0o644)
    for relative in ("vim", "config/nvim", "Wolfram/Applications/Toy", "templates/latex"):
        (assets / relative).mkdir(parents=True, exist_ok=True)
    codex_source = assets / "config/codex/dotfiles.config.toml"
    codex_source.parent.mkdir()
    codex_source.write_text('model = "shared-model"\n')
    for directory in (home / ".ssh", home / ".gnupg"):
        directory.mkdir(mode=0o755)
        directory.chmod(0o755)
    (home / ".ssh/config").write_text("original SSH configuration\n")
    env = {**os.environ, "HOME": str(home), "DOTFILES_DIR": str(assets),
           "XDG_CONFIG_HOME": str(home / "config"), "CODEX_HOME": str(home / "codex"),
           "BOOTSTRAP_PROFILE": "desktop"}

    def run(*arguments, success=True, overrides=None):
        result = subprocess.run(["bash", str(script), *arguments],
                                env={**env, **(overrides or {})}, capture_output=True, text=True)
        assert (result.returncode == 0) == success, result.stdout + result.stderr
        return result.stdout

    def snapshot(directory):
        entries = {}
        for path in [directory, *directory.rglob("*")]:
            info = path.lstat()
            contents = (os.readlink(path) if path.is_symlink() else
                        hashlib.sha256(path.read_bytes()).hexdigest() if path.is_file() else None)
            entries[str(path.relative_to(directory))] = (
                info.st_mode, info.st_mtime_ns, info.st_ctime_ns, contents)
        return entries

    # Dry desktop runs must preserve permissions, contents, links, and directories.
    before = snapshot(root)
    run("--dry", "desktop")
    run("desktop", "--dry")
    run("--clean", "--dry", "desktop")
    run("--clean", "desktop")  # no managed links exist yet
    assert snapshot(root) == before, "inspection or empty cleanup modified the fixture"
    run("desktop", "server", success=False)
    run("--unknown", success=False)
    assert snapshot(root) == before, "argument errors changed configuration"

    run("desktop")
    assert stat.S_IMODE((home / ".ssh").stat().st_mode) == 0o700
    assert stat.S_IMODE((home / ".gnupg").stat().st_mode) == 0o700
    assert stat.S_IMODE((assets / "ssh/config").stat().st_mode) == 0o644, "chmod followed a repository symlink"
    backups = list((home / ".ssh").glob("config.bak.*"))
    assert len(backups) == 1 and backups[0].read_text() == "original SSH configuration\n"

    # Local files, custom links, Codex settings/trust, and backups must survive.
    (home / ".bashrc").unlink()
    (home / ".bashrc").write_text("local edits\n")
    (home / ".vimrc").unlink()
    (home / ".vimrc").symlink_to(root / "custom vimrc")
    (home / ".local/bin/foreign").symlink_to(root / "unrelated command")
    (home / ".local/bin/nested").symlink_to(assets / "scripts/nested/command")
    npmrc = home / "config/npmrc"
    npmrc.unlink()
    npmrc.symlink_to(os.path.relpath(assets / "config/npm/npmrc", npmrc.parent))
    codex = home / "codex/dotfiles.config.toml"
    codex.write_text(codex.read_text() + '\n[projects."/work"]\ntrust_level = "trusted"\n')
    codex_before = snapshot(home / "codex")

    # Remove source files/directories to exercise cleanup of dangling links.
    (assets / "config/gtk-4.0/settings.ini").unlink()
    shutil.rmtree(assets / "scripts")
    shutil.rmtree(assets / "config/nvim")
    shutil.rmtree(assets / "Wolfram/Applications")
    shutil.rmtree(assets / "krita")
    shutil.rmtree(assets / "templates")
    before = snapshot(root)
    run("--dry", "desktop")
    output = run("server", "--clean", "--dry")
    assert "Would remove symlink:" in output
    assert snapshot(root) == before, "cleanup preview modified files or permissions"

    run("--clean", "server")
    assert not (home / ".profile").is_symlink()
    assert not (home / "config/nvim").is_symlink()
    assert not (home / ".local/bin/tool").is_symlink(), "missed a removed script"
    assert not (home / ".Wolfram/Applications/Toy").is_symlink(), "missed a removed Wolfram application"
    assert (home / ".ssh/config").is_symlink(), "server cleanup removed desktop configuration"
    assert (home / "config/fontconfig/fonts.conf").is_symlink()
    assert (home / ".bashrc").read_text() == "local edits\n"
    assert (home / ".vimrc").is_symlink()
    assert (home / ".local/bin/foreign").is_symlink()
    assert (home / ".local/bin/nested").is_symlink()
    assert snapshot(home / "codex") == codex_before

    # Default desktop cleanup removes its additional links, including broken and
    # relative ones. It also works when the entire original checkout is missing.
    moved_assets = root / "moved dotfiles"
    assets.rename(moved_assets)
    run("--clean")
    for relative in (".ssh/config", "config/fontconfig/fonts.conf", "config/npmrc",
                     "config/gtk-4.0/settings.ini", ".gnupg/gpg-agent.conf",
                     ".local/share/krita/paintoppresets/pencil.kpp", "dev/templates/latex"):
        assert not (home / relative).is_symlink(), f"missed managed link: {relative}"
    assert backups[0].read_text() == "original SSH configuration\n", "cleanup restored or modified a backup"
    assert not (home / ".ssh/config").exists(), "cleanup unexpectedly restored a backup"
    assert snapshot(home / "codex") == codex_before
    assert (home / ".ssh").is_dir() and (home / "config/fontconfig").is_dir()
    before = snapshot(root)
    run("--clean", "desktop")
    assert snapshot(root) == before, "repeated cleanup was not idempotent"

    # Explicit opt-ins obey cleanup, and parent symlinks must not turn cleanup
    # into an unlink of repository contents.
    assets = moved_assets
    env["DOTFILES_DIR"] = str(assets)
    (assets / "config/nvim").mkdir()
    protected = assets / "protected-nvim"
    protected.symlink_to(assets / "config/nvim")
    run("nothing", "--neovim", "--clean", overrides={"NVIM_CONFIG_TARGET": str(protected)})
    assert protected.is_symlink(), "cleanup unlinked a path inside the checkout"
    alias = home / "repository-parent"
    alias.symlink_to(assets, target_is_directory=True)
    run("--clean", "nothing", "--neovim", overrides={"NVIM_CONFIG_TARGET": str(alias / "protected-nvim")})
    assert protected.is_symlink(), "cleanup followed a parent symlink into the checkout"
    # Add optional sources, then create and remove their links.
    for name in ("user-dirs.dirs", "user-dirs.conf"):
        (assets / "config" / name).write_text("user directory fixture\n")
    run("nothing", "--user-dirs")
    run("--clean", "--user-dirs", "nothing")
    assert not (home / "config/user-dirs.dirs").is_symlink()

print("makesymlinks CLI checks passed")
PY
