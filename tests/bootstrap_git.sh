#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
source "$repo_dir/bootstrap/lib.sh"
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

upstream="$tmp_dir/upstream"
checkout="$tmp_dir/checkout with spaces"
git init -q --initial-branch=main "$upstream"
git -C "$upstream" config user.name 'Bootstrap Git fixture'
git -C "$upstream" config user.email fixture@example.invalid
printf 'main\n' > "$upstream/source"
git -C "$upstream" add source
git -C "$upstream" commit -qm main
git -C "$upstream" tag release-fixture
git -C "$upstream" checkout -qb exp
printf 'exp\n' >> "$upstream/source"
git -C "$upstream" commit -qam exp
git -C "$upstream" checkout -q main

clone_or_update "$upstream" "$checkout" exp
git -C "$checkout" config user.name 'Bootstrap Git fixture'
git -C "$checkout" config user.email fixture@example.invalid
git -C "$upstream" checkout -q exp
printf 'upstream update\n' >> "$upstream/source"
git -C "$upstream" commit -qam update
git -C "$upstream" checkout -q main
clone_or_update "$upstream" "$checkout"
[[ $(git -C "$checkout" branch --show-current) == exp ]] || fail 'experimental branch was changed'
[[ $(git -C "$checkout" rev-parse HEAD) == "$(git -C "$upstream" rev-parse exp)" ]] \
    || fail 'selected upstream branch was not fast-forwarded'

# ff_ext_packages uses this arrangement: local dev tracks a local base branch.
git -C "$checkout" checkout -q --track -b dev exp
printf 'local work\n' > "$checkout/local-work"
git -C "$checkout" add local-work
git -C "$checkout" commit -qm 'local work'
before=$(git -C "$checkout" rev-parse HEAD)
clone_or_update "$upstream" "$checkout"
[[ $(git -C "$checkout" branch --show-current) == dev ]] || fail 'local work branch was changed'
[[ $(git -C "$checkout" rev-parse HEAD) == "$before" ]] || fail 'local commit was replaced'
[[ $(git -C "$checkout" config branch.dev.remote) == . ]] || fail 'local tracking remote was changed'
[[ $(git -C "$checkout" config branch.dev.merge) == refs/heads/exp ]] || fail 'local tracking branch was changed'

git -C "$checkout" branch --unset-upstream
clone_or_update "$upstream" "$checkout" > "$tmp_dir/untracked.log"
[[ $(git -C "$checkout" branch --show-current) == dev ]] || fail 'branch without upstream was changed'
grep -q 'has no upstream' "$tmp_dir/untracked.log" || fail 'missing upstream was not explained'
git -C "$checkout" checkout -q --detach
clone_or_update "$upstream" "$checkout" > "$tmp_dir/detached.log"
[[ $(git -C "$checkout" rev-parse HEAD) == "$before" ]] || fail 'detached commit was replaced'
grep -q 'Detached checkout' "$tmp_dir/detached.log" || fail 'detached checkout preservation was not explained'

printf 'uncommitted\n' >> "$checkout/source"
clone_or_update "$upstream" "$checkout" main
[[ $(git -C "$checkout" rev-parse HEAD) == "$before" ]] || fail 'dirty checkout was changed'
grep -q uncommitted "$checkout/source" || fail 'dirty source was overwritten'

# Divergence must fail without switching branches or discarding local commits.
diverged="$tmp_dir/diverged"
clone_or_update "$upstream" "$diverged" exp
git -C "$diverged" config user.name 'Bootstrap Git fixture'
git -C "$diverged" config user.email fixture@example.invalid
printf 'local\n' > "$diverged/local"
git -C "$diverged" add local
git -C "$diverged" commit -qm local
before=$(git -C "$diverged" rev-parse HEAD)
git -C "$upstream" checkout -q exp
printf 'diverging upstream\n' >> "$upstream/source"
git -C "$upstream" commit -qam divergence
git -C "$upstream" checkout -q main
if clone_or_update "$upstream" "$diverged" > "$tmp_dir/diverged.log" 2>&1; then
    fail 'divergent branch was accepted'
fi
[[ $(git -C "$diverged" branch --show-current) == exp ]] || fail 'divergent branch was changed'
[[ $(git -C "$diverged" rev-parse HEAD) == "$before" ]] || fail 'divergent local commit was lost'

# Explicit release refs still work, including repeats on detached HEAD.
release="$tmp_dir/release"
clone_or_update "$upstream" "$release" release-fixture
clone_or_update "$upstream" "$release" release-fixture
[[ $(git -C "$release" rev-parse HEAD) == "$(git -C "$upstream" rev-parse release-fixture)" ]] \
    || fail 'explicit release tag was not retained'

# Linked worktrees have a .git file rather than a directory.
git -C "$release" worktree add -q --track -b work "$tmp_dir/worktree" origin/exp
clone_or_update "$upstream" "$tmp_dir/worktree"
[[ $(git -C "$tmp_dir/worktree" branch --show-current) == work ]] || fail 'worktree branch was changed'

printf 'bootstrap Git branch preservation checks passed\n'
