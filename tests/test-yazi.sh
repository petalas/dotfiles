#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_dir=$(mktemp -d /tmp/dotfiles-yazi.XXXXXX)

cleanup() {
	case "$fixture_dir" in
		/tmp/dotfiles-yazi.*) rm -r -- "$fixture_dir" ;;
	esac
}
trap cleanup EXIT

mkdir -p "$fixture_dir/bin"
export HOME="$fixture_dir/home"
export YAZI_TEST_STATE="$fixture_dir/state"
export YAZI_TEST_SCENARIO="$fixture_dir/scenario"
export YAZI_TEST_LOG="$fixture_dir/commands"
export YAZI_CONFIG_HOME="$fixture_dir/yazi-config"
export XDG_CACHE_HOME="$fixture_dir/cache"
mkdir -p "$HOME" "$YAZI_CONFIG_HOME"
touch "$YAZI_CONFIG_HOME/package.toml"

cat >"$fixture_dir/bin/ya" <<'EOF'
#!/usr/bin/env bash
state=$(cat "$YAZI_TEST_STATE")

if [[ "${1:-}" == "--version" ]]; then
	case "$state" in
		legacy) echo "Ya 25.4.8 (test)" ;;
		mismatch|modern) echo "Ya 26.9.1 (test)" ;;
		multiline) printf 'Ya\n    Version: 26.8.15 (test)\n' ;;
		*) exit 1 ;;
	esac
	exit 0
fi

if [[ "${1:-}" == "pkg" && "${2:-}" == "--help" ]]; then
	[[ "$state" == "modern" || "$state" == "mismatch" || "$state" == "multiline" ]]
	exit
fi

if [[ "${1:-}" == "pkg" && "${2:-}" == "install" ]]; then
	if [[ -L ${XDG_CACHE_HOME:-$HOME/.cache}/yazi/packages/fixture/init.lua ]]; then
		echo 'failed to resolve Git symlink target: File name too long' >&2
		exit 1
	fi
	printf 'ya:%s\n' "$*" >>"$YAZI_TEST_LOG"
	[[ "$state" == "modern" && ${YAZI_TEST_FAIL_INSTALL:-0} == 0 ]] || exit 1
	mkdir -p "$YAZI_CONFIG_HOME/plugins/fixture.yazi"
	printf 'return {}\n' >"$YAZI_CONFIG_HOME/plugins/fixture.yazi/main.lua"
	exit 0
fi

exit 2
EOF

cat >"$fixture_dir/bin/yazi" <<'EOF'
#!/usr/bin/env bash
state=$(cat "$YAZI_TEST_STATE")

if [[ "${1:-}" == "--version" ]]; then
	case "$state" in
		legacy|mismatch) echo "Yazi 25.4.8 (test)" ;;
		modern) echo "Yazi 26.9.1 (test)" ;;
		multiline) printf 'Yazi\n    Version: 26.8.15 (test)\n' ;;
		*) exit 1 ;;
	esac
	exit 0
fi

exit 2
EOF


chmod +x "$fixture_dir/bin/ya" "$fixture_dir/bin/yazi"
export PATH="$fixture_dir/bin:$PATH"

export DOTFILES_OS_OVERRIDE=debian
# shellcheck source=../installers/source_installers.sh disable=SC1091
source "$repo_dir/installers/source_installers.sh"
uname() {
	[[ "${1:-}" == -m ]] && { printf 'x86_64\n'; return; }
	command uname "$@"
}

assert_log_line() {
	local expected="$1"
	grep -Fqx "$expected" "$YAZI_TEST_LOG" || {
		echo "Expected command log to contain: $expected" >&2
		exit 1
	}
}

assert_no_log_line() {
	local unexpected="$1"
	if grep -Fqx "$unexpected" "$YAZI_TEST_LOG"; then
		echo "Expected command log not to contain: $unexpected" >&2
		exit 1
	fi
}

# Current Yazi releases print a multiline version block.
printf 'multiline\n' >"$YAZI_TEST_STATE"
yazi_is_compatible
[[ "$(yazi_cli_version)" == 26.8.15 ]]
[[ "$(yazi_fm_version)" == 26.8.15 ]]

# Old or mismatched pairs remain incompatible before replacement.
printf 'legacy\n' >"$YAZI_TEST_STATE"
if yazi_is_compatible; then
	echo "Expected the legacy Yazi pair to be incompatible" >&2
	exit 1
fi
printf 'mismatch\n' >"$YAZI_TEST_STATE"
if yazi_is_compatible; then
	echo "Expected mismatched Yazi versions to be incompatible" >&2
	exit 1
fi

# Install and select the checksummed official release pair.
download_stdout() {
	local digest
	digest=$(printf '%064d\n' 0 | tr 0 "${YAZI_TEST_DIGEST:-a}")
	printf '{"tag_name":"v26.9.1","assets":[{"name":"yazi-x86_64-unknown-linux-gnu.zip","digest":"sha256:%s","browser_download_url":"https://github.com/sxyazi/yazi/releases/download/v26.9.1/yazi-x86_64-unknown-linux-gnu.zip"}]}' "$digest"
}
download_file() {
	printf 'download:%s\n' "$1" >>"$YAZI_TEST_LOG"
	printf 'archive\n' >"$2"
}
# shellcheck disable=SC2317 # Called indirectly by install_yazi.
_yazi_sha256() {
	printf '%064d\n' 0 | tr 0 a
}
unzip() {
	local destination=${4:?}
	local extracted="$destination/yazi-x86_64-unknown-linux-gnu"
	mkdir -p "$extracted"
	cp "$fixture_dir/bin/ya" "$extracted/ya"
	cp "$fixture_dir/bin/yazi" "$extracted/yazi"
}
printf 'modern\n' >"$YAZI_TEST_STATE"
: >"$YAZI_TEST_LOG"
install_yazi >/dev/null
[[ $(command -v ya) == "$HOME/.local/bin/ya" ]]
[[ $(command -v yazi) == "$HOME/.local/bin/yazi" ]]
release_download='download:https://github.com/sxyazi/yazi/releases/download/v26.9.1/yazi-x86_64-unknown-linux-gnu.zip'
assert_log_line "$release_download"
: >"$YAZI_TEST_LOG"
install_yazi >/dev/null
assert_no_log_line "$release_download"
rm "$HOME/.local/bin/ya"
install_yazi >/dev/null
assert_log_line "$release_download"
[[ $(command -v ya) == "$HOME/.local/bin/ya" ]]

[[ $(_yazi_release_layout macos arm64) == $'yazi-aarch64-apple-darwin.zip\tyazi-aarch64-apple-darwin' ]]
[[ $(_yazi_release_layout ubuntu x86_64) == $'yazi-x86_64-unknown-linux-gnu.zip\tyazi-x86_64-unknown-linux-gnu' ]]
if _yazi_release_layout debian mips64 >/dev/null; then
	echo "Expected an unsupported Yazi architecture to be rejected" >&2
	exit 1
fi

# A bad release checksum must not replace the selected pair.
# shellcheck disable=SC2317 # Called indirectly by install_yazi.
_yazi_sha256() {
	printf '%064d\n' 0 | tr 0 b
}
: >"$YAZI_TEST_LOG"
if YAZI_TEST_DIGEST=c install_yazi >/dev/null 2>&1; then
	echo "Expected install_yazi to reject a bad release checksum" >&2
	exit 1
fi
[[ $(command -v ya) == "$HOME/.local/bin/ya" ]]
[[ $(command -v yazi) == "$HOME/.local/bin/yazi" ]]

# package.toml is canonical: restore its locked dependencies in one operation
# instead of re-adding and potentially rewriting each dependency.
printf 'modern\n' >"$YAZI_TEST_STATE"
: >"$YAZI_TEST_LOG"
install_yazi_packages
assert_log_line 'ya:pkg install'
if grep -Fq 'pkg add' "$YAZI_TEST_LOG"; then
	echo "Yazi packages must be restored from package.toml, not re-added" >&2
	exit 1
fi

: >"$YAZI_TEST_LOG"
install_yazi_packages
assert_no_log_line 'ya:pkg install'

rm "$YAZI_CONFIG_HOME/plugins/fixture.yazi/main.lua"
if YAZI_TEST_FAIL_INSTALL=1 install_yazi_packages; then
	echo 'A failed package repair was reported as successful.' >&2
	exit 1
fi
: >"$YAZI_TEST_LOG"
install_yazi_packages
assert_log_line 'ya:pkg install'
[[ -f "$YAZI_CONFIG_HOME/plugins/fixture.yazi/main.lua" ]]

: >"$YAZI_TEST_LOG"
printf '# changed\n' >>"$YAZI_CONFIG_HOME/package.toml"
install_yazi_packages
assert_log_line 'ya:pkg install'

echo "Yazi installer tests passed."
