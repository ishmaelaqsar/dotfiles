# shellcheck shell=bash
# This file holds the global git keys that install.sh writes. There is one
# list, so the install step, `install.sh --check`, and cleanup.sh cannot
# differ. Each of the three iterates these variables and does not repeat the
# keys.
#
# Format: `key=value`, one per line. The value keeps every character after the
# first `=`, so a value can contain `=`.
#
# shellcheck disable=SC2034
# The shell reads $HOME when it sources this file. install.sh writes the
# global config for a real home install only, so a probe run into another
# directory never uses these values.

GIT_USER_NAME="Ishmael Aqsar"
GIT_USER_EMAIL="ishmael-dev@aqsar.dev"

# These keys need nothing beyond git itself.
GIT_BASE_CONFIG="user.name=$GIT_USER_NAME
user.email=$GIT_USER_EMAIL
core.excludesfile=$HOME/.gitignore_global
core.attributesfile=$HOME/.gitattributes"

# git needs these keys before it uses delta to render a diff. install.sh writes
# them only when delta is on PATH, because a core.pager that is not installed
# makes every `git diff` fail.
GIT_DELTA_CONFIG="core.pager=delta
interactive.diffFilter=delta --color-only
delta.navigate=true
delta.side-by-side=true
delta.line-numbers=true
merge.conflictStyle=zdiff3
diff.colorMoved=default"
