case $- in
    *i*) ;;
      *) return;;
esac

# This block handles a TRAMP login from Emacs. TRAMP waits for a prompt that
# ends in #, $, %, >, or ]. The starship prompt ends in another character, so
# the login would block until its timeout. TRAMP logs in over ssh with a dumb
# TERM. The ssh test matters, because bash makes an unset TERM dumb, as in a
# container with no tty. A local M-x shell also has a dumb TERM, but comint
# sets INSIDE_EMACS, which ssh does not pass on.
if [[ $TERM == dumb && -n ${SSH_CONNECTION:-} && -z ${INSIDE_EMACS:-} ]]; then
    PS1='$ '
    return
fi

# ============================================================
# Prompt
# ============================================================

if command -v starship >/dev/null 2>&1; then
    eval "$(starship init bash)"
else
    PS1='\u@\h:\w\$ '
fi

# ============================================================
# History
# ============================================================

# ignoreboth is ignorespace plus ignoredups. A command that starts with a space
# stays out of the file, which matters for anything that holds a secret.
export HISTCONTROL=ignoreboth
export HISTSIZE=10000
export HISTFILESIZE=20000

# Keep a value out of the file even when you forget the leading space.
export HISTIGNORE='add_secret *:manage-secrets encrypt *:* --password *:* --token *'

# Append instead of overwrite, so two shells do not lose each other's history.
shopt -s histappend

# ============================================================
# Aliases and helpers
# ============================================================

if [[ -f ~/.aliases ]]; then
    . ~/.aliases
fi

if [[ -f ~/.helpers ]]; then
    . ~/.helpers
fi

# .bash_profile exports WORKSPACE for the local workspace, and install.sh
# creates the directory, so this only adds the shortcut.
if [[ -d "${WORKSPACE:-}" ]]; then
    alias ws='cd "$WORKSPACE"'
fi

# ============================================================
# GPG and SSH agent
# ============================================================

export GPG_TTY=$(tty)

unset SSH_AGENT_PID
if command -v gpgconf >/dev/null; then
    # Only export a socket that gpgconf named. An empty value leaves ssh with
    # no agent and no error.
    __gpg_ssh_sock=$(gpgconf --list-dirs agent-ssh-socket 2>/dev/null)
    if [ -n "$__gpg_ssh_sock" ]; then
        export SSH_AUTH_SOCK="$__gpg_ssh_sock"
    else
        echo "gpg-agent named no ssh socket; ssh has no agent." >&2
    fi
    unset __gpg_ssh_sock
fi

# Tell a running agent which terminal to draw the PIN prompt on. The test
# matters. This call starts the agent when none runs, and the start probes the
# card reader. The probe blocks a new shell for several seconds when no card
# is in. A stopped agent does not need the call: the first gpg command starts
# it with the exported GPG_TTY.
if [[ -S "$(gpgconf --list-dirs agent-socket 2>/dev/null)" ]]; then
    gpg-connect-agent updatestartuptty /bye >/dev/null 2>&1
fi

# ============================================================
# YubiKey subkey expiry
# ============================================================

# In the first shell 24 hours after the last check, check whether a YubiKey
# subkey is close to its expiry. yk prints output only when maintenance is
# due. The stamp holds the time of the last check. On both find variants,
# `find -mtime +0` is true when the stamp is more than 24 hours old.
if command -v yk >/dev/null 2>&1 && [[ -f "${YK_PUBKEY:-}" ]]; then
    __yk_stamp="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/yk-remind"
    if [[ ! -f "$__yk_stamp" || -n "$(find "$__yk_stamp" -mtime +0 2>/dev/null)" ]]; then
        mkdir -p "${__yk_stamp%/*}" && touch "$__yk_stamp"
        # remind exits 1 when it prints a reminder. Do not pass that status on.
        yk remind || true
    fi
    unset __yk_stamp
fi

# ============================================================
# Shell completion
# ============================================================

if ! shopt -oq posix; then
    # The first file is bash-completion@2 on macOS. It returns at once under a
    # bash older than 4.2, such as /bin/bash.
    if [[ -f /opt/homebrew/etc/profile.d/bash_completion.sh ]]; then
        . /opt/homebrew/etc/profile.d/bash_completion.sh
    elif [[ -f /usr/share/bash-completion/bash_completion ]]; then
        . /usr/share/bash-completion/bash_completion
    elif [[ -f /etc/bash_completion ]]; then
        . /etc/bash_completion
    fi
fi

# fzf keys: C-r searches the history, C-t picks a file, and M-c picks a
# directory and enters it. The pickers get their lists from fd where it
# exists. `fzf --bash` prints the key bindings. fzf before 0.48 has no such
# flag and fails, so the shell uses the output only when the call succeeds.
if command -v fzf >/dev/null 2>&1 && __fzf_init="$(fzf --bash 2>/dev/null)"; then
    eval "$__fzf_init"
    __fd_bin="$(command -v fd || command -v fdfind)"
    if [[ -n "$__fd_bin" ]]; then
        export FZF_CTRL_T_COMMAND="$__fd_bin --type f --hidden --exclude .git"
        export FZF_ALT_C_COMMAND="$__fd_bin --type d --hidden --exclude .git"
    fi
    unset __fd_bin
fi
unset __fzf_init

# A tool builds its completion script on every call. kubectl takes more time
# than the rest of this file. __source_cached <name> <command…> sources the
# output of <command> from a cache file, and builds the file again when the
# binary is newer than it.
__source_cached() {
    local name="$1" bin file
    shift
    bin="$(type -P "$1")" || return 0
    file="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/$name-completion.bash"
    if [[ ! -s "$file" || "$bin" -nt "$file" ]]; then
        mkdir -p "${file%/*}"
        "$@" > "$file.$$" 2>/dev/null && mv "$file.$$" "$file" || { rm -f "$file.$$"; return 0; }
    fi
    . "$file"
}

__source_cached kubectl kubectl completion bash

# podman completion. bin/docker is a shell script that runs podman, so the
# same completer serves `docker`. head reads the first lines of the shim, and
# never scans a binary.
if command -v podman >/dev/null 2>&1; then
    __source_cached podman podman completion bash
    __docker_bin="$(command -v docker)"
    if [[ -n "$__docker_bin" ]] && head -c 512 "$__docker_bin" | grep -q podman; then
        complete -o default -F __start_podman docker
    fi
    unset __docker_bin
fi

# The fnm env output holds a path for each shell session, so it cannot come
# from a cache. Only the completions do.
if command -v fnm >/dev/null 2>&1; then
    eval "$(fnm env --use-on-cd --shell bash)"
    __source_cached fnm fnm completions --shell bash
fi
unset -f __source_cached

# gcloud completion, from the SDK tarball under $HOME. The SDK provides the
# completer as a file, so the file test is the direct check. A package install
# puts its own where bash-completion already searches.
if [[ -f "$HOME/google-cloud-sdk/completion.bash.inc" ]]; then
    . "$HOME/google-cloud-sdk/completion.bash.inc"
fi

# direnv loads a directory's .envrc on cd. It comes after starship, so its
# hook wraps the prompt command that starship set.
if command -v direnv >/dev/null 2>&1; then
    eval "$(direnv hook bash)"
fi

# Inside an eat buffer in Emacs, this block gives directory tracking and
# prompt navigation. eat sets the variable, so every other shell skips this.
# The script enables itself only under eat's own TERM, so source it first.
# Then give every program the xterm name. eat's terminfo exists on this
# machine only, and a host you ssh to would print "unknown terminal". eat
# emulates xterm, so the change loses nothing, and COLORTERM keeps the 24-bit
# colour that the xterm entry does not declare.
if [[ -n "${EAT_SHELL_INTEGRATION_DIR:-}" ]]; then
    source "$EAT_SHELL_INTEGRATION_DIR/bash"
    export TERM=xterm-256color COLORTERM=truecolor
fi

# ============================================================
# User-specific extensions
# ============================================================

if [[ -d ~/.bashrc.d ]]; then
    for rc in ~/.bashrc.d/*; do
        [[ -r "$rc" ]] && . "$rc"
    done
fi
unset rc
