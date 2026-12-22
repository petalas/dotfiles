#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
fixture=$(mktemp -d /tmp/dotfiles-opencode-desktop.XXXXXX)
trap 'rm -rf "$fixture"' EXIT
mkdir -p "$fixture/bin" "$fixture/home/.opencode/bin"
log="$fixture/commands"
export OPENCODE_TEST_LOG="$log" OPENCODE_TEST_STATUS="$fixture/dpkg-status"

# The CLI is already installed; it must never count as the desktop app.
printf '#!/usr/bin/env bash\nexit 0\n' >"$fixture/home/.opencode/bin/opencode"
cat >"$fixture/bin/dpkg-query" <<'EOF'
#!/usr/bin/env bash
[[ "${!#}" == opencode && -s "$OPENCODE_TEST_STATUS" ]] || exit 1
cat "$OPENCODE_TEST_STATUS"
EOF
cat >"$fixture/bin/brew" <<'EOF'
#!/usr/bin/env bash
printf 'brew %s\n' "$*" >>"$OPENCODE_TEST_LOG"
[[ "$1" != list ]]
EOF
chmod +x "$fixture/bin"/* "$fixture/home/.opencode/bin/opencode"

(
    export HOME="$fixture/home" DOTFILES_OS_OVERRIDE=debian
    export PATH="$HOME/.opencode/bin:$fixture/bin:$PATH"
    # shellcheck source=../installers/source_installers.sh disable=SC1091
    source "$repo_dir/installers/source_installers.sh"
    machine=x86_64 latest_tag=v2.6.7 payload='desktop deb'
    uname() { [[ "${1:-}" == -m ]] && printf '%s\n' "$machine" || command uname "$@"; }
    github_latest_tag() { [[ "$1" == anomalyco/opencode ]] && printf '%s\n' "$latest_tag"; }
    download_file() {
        local digest
        printf 'download %s\n' "$1" >>"$log"
        if [[ "$1" != */SHA256SUMS ]]; then printf '%s' "$payload" >"$2"; return; fi
        digest=$(printf 'desktop deb' | shasum -a 256 | awk '{ print $1 }')
        printf '%s  opencode-desktop-linux-%s.deb\n' "$digest" amd64 "$digest" arm64 >"$2"
    }
    linux_packages_install() { printf 'install %s\n' "${1##*/}" >>"$log"; }
    release=https://github.com/anomalyco/opencode/releases/download/v2.6.7

    # A present CLI does not suppress the desktop install.
    : >"$log"
    install_opencode_desktop >/dev/null
    [[ $(cat "$log") == "download $release/opencode-desktop-linux-amd64.deb
download $release/SHA256SUMS
install opencode.deb" ]]

    # The current version is left alone; older and removed packages install.
    printf 'ii  2.6.7\n' >"$OPENCODE_TEST_STATUS"
    : >"$log"
    install_opencode_desktop >/dev/null
    [[ ! -s "$log" ]]
    machine=aarch64
    for status in 'ii  2.6.6' 'rc  2.6.7'; do
        printf '%s\n' "$status" >"$OPENCODE_TEST_STATUS"
        : >"$log"
        install_opencode_desktop >/dev/null
        grep -Fxq "download $release/opencode-desktop-linux-arm64.deb" "$log"
        grep -Fxq 'install opencode.deb' "$log"
    done

    # Nothing unverified or unexpected reaches the package manager.
    expect_rejection() {
        : >"$log"
        if install_opencode_desktop >/dev/null 2>&1; then
            printf 'Expected the OpenCode desktop installer to reject %s.\n' "$1" >&2
            exit 1
        fi
        if grep -q '^install ' "$log"; then exit 1; fi
    }
    payload='tampered deb'; expect_rejection 'a checksum mismatch'; payload='desktop deb'
    latest_tag=cli-rs-v0.1.0; expect_rejection 'an unexpected release tag'; latest_tag=v2.6.7
    machine=mips64; expect_rejection 'an unsupported architecture'

    export DOTFILES_OS_OVERRIDE=arch
    : >"$log"
    install_opencode_desktop
    [[ $(cat "$log") == 'install opencode-desktop' ]]
    export DOTFILES_OS_OVERRIDE=macos
    : >"$log"
    install_opencode_desktop
    grep -Fxq 'brew install --cask opencode-desktop' "$log"
)

printf 'OpenCode desktop installation tests passed.\n'
