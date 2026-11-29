#!/usr/bin/env bash
# Restore repositories, plugins, caches, and other generated tool state after
# the tracked configuration has been linked.
set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$root_dir"
# shellcheck source=lib/git-sync.sh
source lib/git-sync.sh
# shellcheck source=lib/link.sh
source lib/link.sh
# shellcheck source=lib/obsidian.sh
source lib/obsidian.sh
# shellcheck source=lib/yazi.sh
source lib/yazi.sh

failures=()
run_best_effort() {
    local label="$1" started=$SECONDS
    shift
    printf '\n==> %s\n' "$label"
    if ! "$@"; then
        echo "Warning: $label failed; continuing." >&2
        failures+=("$label")
        if [[ -n "${DOTFILES_UPDATE_FAILURES_FILE:-}" ]]; then
            printf '%s\n' "$label" >>"$DOTFILES_UPDATE_FAILURES_FILE"
        fi
    fi
    if [[ "${DOTFILES_UPD_RECONCILING:-0}" == 1 ]]; then
        printf ':: Reconciled %s in %ss\n' "$label" "$((SECONDS - started))"
    fi
}

setup_nvim_repository() {
    local destination="$HOME/.config/nvim" repository=https://github.com/petalas/nvim.git
    if [[ "${DOTFILES_UPD_RECONCILING:-0}" == 1 && -d "$destination/.git" && -r lib/nvim-sync.sh &&
          "${XDG_CONFIG_HOME:-$HOME/.config}/nvim" == "$destination" ]]; then
        _git_origin_matches "$destination" "$repository" || return 1
        echo 'The Neovim configuration will sync later in this updater run.'
        return 0
    fi
    clone_or_ff "$repository" "$destination" custom
}

setup_notes_repository() {
    local destination="$HOME/git/notes"
    local repository=https://github.com/petalas/notes.git

    if [[ -d "$destination/.git" ]]; then
        _git_origin_matches "$destination" "$repository"
        return
    fi
    if [[ -e "$destination" ]]; then
        echo "Cannot clone notes repository over existing path: $destination" >&2
        return 1
    fi
    if ! command -v gh >/dev/null 2>&1 ||
        ! gh auth status --hostname github.com >/dev/null 2>&1; then
        echo "Notes repository skipped: authenticate with 'gh auth login --hostname github.com --git-protocol https --web', then rerun ./setup-tools.sh." >&2
        return 0
    fi

    mkdir -p "$HOME/git"
    GIT_CONFIG_COUNT=2 \
    GIT_CONFIG_KEY_0=credential.https://github.com.helper \
    GIT_CONFIG_VALUE_0='' \
    GIT_CONFIG_KEY_1=credential.https://github.com.helper \
    GIT_CONFIG_VALUE_1='!gh auth git-credential' \
        clone_or_ff "$repository" "$destination" main
}

setup_notes_vault() {
    setup_notes_repository || return
    link_obsidian_vault_settings "$root_dir"
}

setup_tmux_plugins() {
    clone_or_ff https://github.com/tmux-plugins/tpm.git "$HOME/.tmux/plugins/tpm"
    command -v tmux >/dev/null 2>&1 || return 0
    tmux start-server \; source-file "$HOME/.tmux.conf"
    _git_retry "Installing tmux plugins" "$HOME/.tmux/plugins/tpm/bin/install_plugins"
}

rebuild_bat_cache() {
    local output result=0
    command -v bat >/dev/null 2>&1 || return 0
    output=$(bat cache --build 2>&1) || result=$?
    printf '%s\n' "$output" | awk '!/^No syntaxes were found in .*\/syntaxes.*, using the default set\.$/'
    return "$result"
}

run_best_effort "Neovim configuration repository" setup_nvim_repository
run_best_effort "Notes vault repository" setup_notes_vault
run_best_effort "tmux plugins" setup_tmux_plugins
if command -v yazi >/dev/null 2>&1 || command -v ya >/dev/null 2>&1; then
    run_best_effort "Yazi packages" install_yazi_packages
fi
run_best_effort "bat cache" rebuild_bat_cache

if ((${#failures[@]})); then
    printf '\nGenerated tool setup failed: %s\n' "${failures[*]}" >&2
    exit 1
fi
