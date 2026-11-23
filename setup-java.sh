#!/usr/bin/env bash
set -euo pipefail

# Java through sdkman (multiple JDKs, cross-platform): the latest LTS Temurin,
# maven and gradle, and jdtls (LSP) where a package exists. JDWP/jdb debugging
# is part of the JDK. The shell init goes in ~/.bashrc.d/sdkman. Idempotent.

# The sdkman installer and `sdk install` always act, so a dry run could plan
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

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/pkg.sh"
# Repeat the warnings at exit, also on an early exit or a failure.
trap '__warn_summary "step(s)"' EXIT
PKG_MGR="$(__detect_pkg_mgr)"
__pkg_refresh "$PKG_MGR"

# The sdkman installer refuses to run without zip and unzip. macOS has both.
# A minimal Arch or Debian does not.
__pkg_install "$PKG_MGR" zip unzip

if [ ! -d "$HOME/.sdkman" ]; then
    echo "Installing sdkman..."
    # -f: never pipe an HTTP error page into bash.
    curl -fsSL "https://get.sdkman.io?rcupdate=false" | bash
fi

# sdkman's shell functions are not nounset-safe, so use set +u for all of them
set +u
# shellcheck disable=SC1091
source "$HOME/.sdkman/bin/sdkman-init.sh"

BASHRC_D="$HOME/.bashrc.d"
mkdir -p "$BASHRC_D"
if [ ! -f "$BASHRC_D/sdkman" ]; then
    cat <<'EOF' > "$BASHRC_D/sdkman"
# managed-by-dotfiles (cleanup.sh removes files carrying this marker)
export SDKMAN_DIR="$HOME/.sdkman"
[[ -s "$HOME/.sdkman/bin/sdkman-init.sh" ]] && source "$HOME/.sdkman/bin/sdkman-init.sh"
EOF
    echo "Wrote $BASHRC_D/sdkman"
fi

# </dev/null makes sdk's "set as default?" prompt take its default (yes)
command -v java >/dev/null 2>&1 || sdk install java < /dev/null || __warn "java install failed."
command -v mvn >/dev/null 2>&1  || sdk install maven < /dev/null || __warn "maven install failed."
command -v gradle >/dev/null 2>&1 || sdk install gradle < /dev/null || __warn "gradle install failed."
set -u

# jdtls (LSP) has a package in brew and the AUR only
if ! command -v jdtls >/dev/null 2>&1; then
    case "$PKG_MGR" in
        brew|yay|paru) __pkg_raw "$PKG_MGR" jdtls || __warn "jdtls install failed." ;;
        pacman)   __warn "jdtls is AUR-only and this box has no AUR helper. Run install.sh to bootstrap yay, then re-run this script." ;;
        *)        echo "Note: no jdtls package for $PKG_MGR — install manually or let the editor manage it." ;;
    esac
fi

echo "Done. $(java -version 2>&1 | head -1)"
