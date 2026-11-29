#!/usr/bin/env bash
# Consume plain brew fetch output and report package-level progress. Manifests
# and retries are part of their package, so they never increase the total.
set -eo pipefail
source "$(dirname "$0")/update-report.sh"

packages=()
states=()
for package in "$@"; do
    packages+=("$package")
    states+=(waiting)
done
total=${#packages[@]}
ready=0
failed=0
group=
started=$SECONDS
started_at=$(date +%s)
last_render=

# A cask installer may have no token in its filename. Match its URL's cache
# key. Core formula partial filenames include the formula token.
partial_bytes() {
    local name=$1 partial key metadata bytes modified
    [[ -n "${DOTFILES_BREW_FETCH_CACHE:-}" ]] || return 0
    if [[ "$group" == cask ]]; then
        key=$(awk -F '\t' -v name="$name" '$1 == name { print $2; exit }' <<<"${DOTFILES_BREW_CASK_KEYS:-}")
        [[ -n "$key" ]] || return 0
    fi
    for partial in "$DOTFILES_BREW_FETCH_CACHE"/downloads/*.incomplete; do
        case "$group:${partial##*/}" in
            formula:*--"${name##*/}"--*|formula:*--"${name##*/}"-[0-9]*.bottle*.tar.gz.incomplete|cask:"$key"--*)
                metadata=$(stat -f '%z %m' "$partial" 2>/dev/null) || continue
                read -r bytes modified <<<"$metadata"
                [[ "$bytes" =~ ^[0-9]+$ && "$modified" =~ ^[0-9]+$ ]] || continue
                if ((bytes > 0 && modified >= started_at)); then
                    printf '%s\n' "$bytes"
                    return 0
                fi
                ;;
        esac
    done
}

render() {
    _update_report_tty || return 0
    local elapsed=$((SECONDS - started)) frame="$ready:$failed:$group" i name bytes
    [[ "$last_render" != "$elapsed:$frame" ]] || return 0
    last_render="$elapsed:$frame"
    local message="Downloads (${elapsed}s)" pending='' active=''
    ((failed == 0)) || message+=", $failed failed"
    for ((i=0; i<total; i++)); do
        [[ ${packages[i]} == "$group:"* && ${states[i]} == waiting ]] || continue
        name=${packages[i]#*:}
        bytes=$(partial_bytes "$name")
        if [[ -n "$bytes" ]]; then active+=" $name ($((bytes / 1024)) KiB)"
        else pending+=" $name"; fi
    done
    [[ -z "$active" ]] || message+=" | Active:$active"
    [[ -z "$pending" ]] || message+=" | Pending:$pending"
    update_report_bar "$ready" "$total" "$message" 16
}

record_package() {
    local name=$1 next_state=$2 i match=-1
    for ((i=0; i<total; i++)); do
        [[ ${packages[i]} == "$group:$name" || ${packages[i]} == "$group:"*/"$name" ]] || continue
        ((match < 0)) || return 0
        match=$i
    done
    ((match >= 0)) && [[ ${states[match]} == waiting ]] || return 0
    states[match]=$next_state
    if [[ "$next_state" == ready ]]; then ready=$((ready + 1))
    else failed=$((failed + 1)); fi
    return 0
}

render
while :; do
    if IFS= read -r -t 1 line; then
        case "$line" in
            $'\037'group:*) group=${line#*:} ;;
            $'\037'end:*)
                for ((i=0; i<total; i++)); do
                    [[ ${packages[i]} == "$group:"* && ${states[i]} == waiting ]] || continue
                    if [[ "$line" == *:0 ]]; then
                        states[i]=ready; ready=$((ready + 1))
                    else
                        states[i]=unconfirmed
                    fi
                done
                group=
                ;;
            *)
                printf '%s\n' "$line"
                case "$line" in
                    '✔︎ Bottle Manifest '*|'✘ Bottle Manifest '*) ;;
                    '✔︎ Bottle '*|'✔︎ Cask '*|'✔︎ Formula '*)
                        item=${line#* }; item=${item#* }
                        record_package "${item%% *}" ready ;;
                    '✘ Bottle '*|'✘ Cask '*|'✘ Formula '*)
                        item=${line#* }; item=${item#* }
                        record_package "${item%% *}" failed ;;
                esac
                ;;
        esac
    else
        read_status=$?
        ((read_status > 128)) || break
    fi
    render
done
update_report_clear
summary="$ready of $total Homebrew downloads complete"
((failed == 0)) || summary+=", $failed failed"
((ready + failed == total)) || summary+=", $((total - ready - failed)) unconfirmed"
update_report_note "$summary."
printf ':: Finished Homebrew prefetch in %ss\n' "$((SECONDS - started))"
