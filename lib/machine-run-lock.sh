#!/usr/bin/env bash
# macOS setup and upd share the lock. Descriptor 8 stays open through the
# updater's post-pull exec and in its installation-plan child.
dotfiles_lock_machine_run() {
    local state_dir=${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles
    local lock_file=$state_dir/machine-run.lock old_umask lock_result=0
    local inherited_identity lock_identity

    [[ -x /usr/bin/lockf ]] || return 0
    # Bash and Zsh resolve /dev/fd differently. Stat the inherited descriptor
    # directly by passing it to stat as standard input.
    if inherited_identity=$({ /usr/bin/stat -f '%d:%i' <&8; } 2>/dev/null) &&
       lock_identity=$(/usr/bin/stat -L -f '%d:%i' "$lock_file" 2>/dev/null) &&
       [[ "$inherited_identity" == "$lock_identity" ]]; then
        /usr/bin/lockf -s -t 0 8
        return $?
    fi
    old_umask=$(umask)
    umask 077
    if ! mkdir -p "$state_dir" || ! exec 8>>"$lock_file"; then
        umask "$old_umask"
        return 1
    fi
    umask "$old_umask"
    /usr/bin/lockf -s -t 0 8 || lock_result=$?
    case "$lock_result" in
        0) return 0 ;;
        75) printf 'Another dotfiles setup or update is running. See %s for run logs.\n' "$state_dir" >&2 ;;
        *) printf 'Could not lock the dotfiles run at %s.\n' "$lock_file" >&2 ;;
    esac
    exec 8>&-
    return "$lock_result"
}
