#!/usr/bin/env bash
# Sync engine test. It runs a scratch copy of lib/sync-dotfiles against
# scratch home directories. It needs bash and python3, and runs from any
# directory:
#
#   bash test/sync.sh
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAIL=0
pass() { echo "PASS: $*"; }
flunk(){ echo "FAIL: $*"; FAIL=1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# The engine links the dotfiles/ directory beside its own lib/. A copy of the
# script therefore syncs the scratch tree, and never this repository.
SRC="$WORK/repo/dotfiles"
mkdir -p "$WORK/repo/lib" "$SRC/.config/app"
cp "$REPO/lib/sync-dotfiles" "$WORK/repo/lib/"
echo "rc" > "$SRC/.rc"
echo "conf" > "$SRC/.config/app/conf"
run_sync() { python3 "$WORK/repo/lib/sync-dotfiles" "$@" >/dev/null 2>&1; }

mkdir "$WORK/fresh"
run_sync "$WORK/fresh" && run_sync --check "$WORK/fresh" \
    && pass "a fresh sync links every file" || flunk "a fresh sync does not pass its own check"

# This case is a directory link into the repository. A write through it goes
# to the repository file itself.
mkdir -p "$WORK/linked/.config"
ln -s "$SRC/.config/app" "$WORK/linked/.config/app"
run_sync "$WORK/linked"
[ -f "$SRC/.config/app/conf" ] && [ ! -L "$SRC/.config/app/conf" ] && [ ! -e "$SRC/.config/app/conf.bak" ] \
    && pass "a directory link into the repository leaves the repository file alone" \
    || flunk "a directory link into the repository moved the repository file"
[ -d "$WORK/linked/.config/app" ] && [ ! -L "$WORK/linked/.config/app" ] && [ -L "$WORK/linked/.config/app/conf" ] \
    && pass "the directory link becomes a directory of file links" \
    || flunk "the directory link is not a directory of file links"

# A directory link to another place is yours: the file links go through it.
mkdir -p "$WORK/foreign/.config" "$WORK/elsewhere"
ln -s "$WORK/elsewhere" "$WORK/foreign/.config/app"
run_sync "$WORK/foreign"
[ -L "$WORK/foreign/.config/app" ] && [ -L "$WORK/elsewhere/conf" ] \
    && pass "a directory link to another place stays" || flunk "a directory link to another place did not stay"

# Another checkout at ~/.dotfiles owns the home directory.
mkdir -p "$WORK/owned/.dotfiles"
if HOME="$WORK/owned" run_sync; then
    flunk "the sync relinked a home directory that another checkout owns"
else
    [ ! -e "$WORK/owned/.rc" ] && pass "the sync refuses a home directory that another checkout owns" \
        || flunk "the sync refused, but linked a file first"
fi
HOME="$WORK/owned" run_sync --dry-run && [ ! -e "$WORK/owned/.rc" ] \
    && pass "a dry run is allowed there, and changes nothing" || flunk "a dry run failed there, or linked a file"
HOME="$WORK/owned" run_sync --force && [ -L "$WORK/owned/.rc" ] \
    && pass "--force links there" || flunk "--force did not link there"

# A directory that leaves the repository has no mirror to scan, so git history
# names its links. The sync prunes them, and removes the mirror when nothing
# else is in it. The machine's git config must not change the scratch commits.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
mkdir -p "$SRC/.config/gone" "$WORK/pruned" "$WORK/kept"
echo "conf" > "$SRC/.config/gone/conf"
git init -q -b main "$WORK/repo"
git -C "$WORK/repo" add -A
git -C "$WORK/repo" commit -q -m "add"
run_sync "$WORK/pruned"
run_sync "$WORK/kept"
echo "mine" > "$WORK/kept/.config/gone/local"
git -C "$WORK/repo" rm -q -r dotfiles/.config/gone
git -C "$WORK/repo" commit -q -m "remove"
run_sync "$WORK/pruned"
run_sync "$WORK/kept"
[ ! -e "$WORK/pruned/.config/gone" ] && [ ! -L "$WORK/pruned/.config/gone/conf" ] \
    && pass "a directory that leaves the repository takes its links and its empty mirror with it" \
    || flunk "a directory that left the repository keeps its links"
[ ! -L "$WORK/kept/.config/gone/conf" ] && [ -f "$WORK/kept/.config/gone/local" ] \
    && pass "a file of yours in that mirror stays" || flunk "the prune did not leave your file and remove the link"

exit "$FAIL"
