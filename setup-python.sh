#!/usr/bin/env bash
set -euo pipefail

# Python through uv, which manages interpreters itself, so no distro pythons.
# The script also installs ruff (lint, format, and LSP), basedpyright
# (type-checking LSP), and debugpy (DAP debugger) as uv tools. Idempotent.

# The uv installer and `uv tool install` always act, so a dry run could plan
# only a part of the work. It stops instead.
case "${1:-}" in
    -h|--help)
        sed -n '3,/^$/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
        exit 0
        ;;
    -*)
        echo "Unknown option: $1" >&2
        echo "Usage: $(basename "${BASH_SOURCE[0]}") [-h]" >&2
        exit 2
        ;;
esac
if [ "${DOTFILES_DRY_RUN:-0}" = "1" ]; then
    echo "$(basename "${BASH_SOURCE[0]}"): no dry run. It installs, or it does not run." >&2
    exit 2
fi

if ! command -v uv >/dev/null 2>&1; then
    echo "Installing uv..."
    # With --no-modify-path the installer does not append to ~/.bashrc and
    # ~/.bash_profile. The dotfiles already put ~/.local/bin on PATH.
    curl -LsSf https://astral.sh/uv/install.sh | sh -s -- --no-modify-path
    export PATH="$HOME/.local/bin:$PATH"
fi

echo "Installing Python tools (ruff, basedpyright, debugpy)..."
uv tool install ruff        || echo "Warning: ruff install failed." >&2
uv tool install basedpyright || echo "Warning: basedpyright install failed." >&2
uv tool install debugpy     || echo "Warning: debugpy install failed." >&2

echo "Done. $(uv --version). Tools land in ~/.local/bin (already on PATH)."
