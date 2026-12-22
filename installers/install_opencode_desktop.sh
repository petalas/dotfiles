#!/usr/bin/env bash

_opencode_desktop_deb() {
    case "$1" in
        x86_64|amd64) printf 'opencode-desktop-linux-amd64.deb\n' ;;
        aarch64|arm64) printf 'opencode-desktop-linux-arm64.deb\n' ;;
        *)
            printf 'Unsupported OpenCode desktop architecture: %s\n' "$1" >&2
            return 1
            ;;
    esac
}

# The deb is named `opencode` and installs /usr/bin/opencode, the CLI's command
# name, so ask dpkg instead of looking for an `opencode` command.
_opencode_desktop_deb_version() {
    dpkg-query -W -f='${db:Status-Abbrev} ${Version}\n' opencode 2>/dev/null |
        awk '$1 == "ii" { print $2 }'
}

_install_opencode_desktop_deb() {
    local asset base_url tag
    asset=$(_opencode_desktop_deb "$(uname -m)") || return 1
    tag=$(github_latest_tag anomalyco/opencode) || return 1
    [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
        printf 'Unexpected OpenCode release tag: %s\n' "$tag" >&2
        return 1
    }
    if [[ "$(_opencode_desktop_deb_version || true)" == "${tag#v}" ]]; then
        echo 'The latest OpenCode desktop app is already installed.'
        return 0
    fi

    echo "Installing/updating the OpenCode desktop app..."
    base_url="https://github.com/anomalyco/opencode/releases/download/$tag"
    linux_install_deb_url "$base_url/$asset" opencode "$base_url/SHA256SUMS"
}

install_opencode_desktop() {
    local os
    os=$(dotfiles_os) || return 1
    case "$os" in
        macos)
            brew list --cask opencode-desktop >/dev/null 2>&1 ||
                brew install --cask opencode-desktop
            ;;
        ubuntu|debian) _install_opencode_desktop_deb ;;
        arch) linux_packages_install opencode-desktop ;;
        *) return 1 ;;
    esac
}
