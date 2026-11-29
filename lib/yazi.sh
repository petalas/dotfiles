#!/usr/bin/env bash

# Shared Yazi compatibility and package-restoration helpers.
# Yazi requires `ya` and `yazi` to have exactly matching versions, and this
# repository's configuration requires the modern `ya pkg` package manager.

_yazi_version() {
	awk '
		NR == 1 && NF >= 2 { print $2; exit }
		$1 == "Version:" { print $2; exit }
	'
}

yazi_cli_version() {
	local cli
	cli=$(command -v ya) || return 1
	_yazi_binary_version "$cli"
}

yazi_fm_version() {
	local fm
	fm=$(command -v yazi) || return 1
	_yazi_binary_version "$fm"
}

_yazi_binary_version() {
	"$1" --version 2>/dev/null | _yazi_version
}

_yazi_pair_is_compatible() {
	local cli=$1 fm=$2 cli_version fm_version
	[[ -x "$cli" && -x "$fm" ]] || return 1
	cli_version=$(_yazi_binary_version "$cli") || return 1
	fm_version=$(_yazi_binary_version "$fm") || return 1
	[[ -n "$cli_version" && "$cli_version" == "$fm_version" ]] || return 1
	"$cli" pkg --help >/dev/null 2>&1
}

yazi_is_compatible() {
	local cli fm
	cli=$(command -v ya) || return 1
	fm=$(command -v yazi) || return 1
	_yazi_pair_is_compatible "$cli" "$fm"
}

print_yazi_compatibility_error() {
	local cli_path fm_path cli_version fm_version
	cli_path=$(command -v ya 2>/dev/null || printf 'missing')
	fm_path=$(command -v yazi 2>/dev/null || printf 'missing')
	cli_version=$(yazi_cli_version 2>/dev/null || printf 'unknown')
	fm_version=$(yazi_fm_version 2>/dev/null || printf 'unknown')

	printf 'Yazi is incompatible with the managed configuration.\n' >&2
	printf '  ya:   %s (version %s)\n' "$cli_path" "$cli_version" >&2
	printf '  yazi: %s (version %s)\n' "$fm_path" "$fm_version" >&2
	printf 'Expected matching versions with support for `ya pkg`.\n' >&2
}

_yazi_package_fingerprint() (
	set -o pipefail
	local config_home=$1 entry cli_version
	local -a digest=(shasum -a 256)
	command -v sha256sum >/dev/null 2>&1 && digest=(sha256sum)
	cli_version=$(yazi_cli_version) || return 1
	{
		printf '%s\n' "$config_home" "$cli_version"
		for entry in package.toml plugins flavors; do
			if [[ -e "$config_home/$entry" ]]; then
				find -L "$config_home/$entry" -type d -print -o -type f -exec "${digest[@]}" {} + ||
					return 1
			fi
		done
	} | LC_ALL=C sort | "${digest[@]}"
)

_record_yazi_package_state() {
	local config_home=$1 state_file=$2 fingerprint temporary
	fingerprint=$(_yazi_package_fingerprint "$config_home") || return 0
	mkdir -p "${state_file%/*}" || return 0
	temporary=$(mktemp "$state_file.XXXXXX") || return 0
	if ! printf '%s\n' "$fingerprint" >"$temporary" || ! mv -f "$temporary" "$state_file"; then
		rm -f "$temporary" || true
	fi
}

install_yazi_packages() {
	local config_home="${YAZI_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/yazi}"
	local state_file="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/yazi-packages.fingerprint"
	local fingerprint

	if ! yazi_is_compatible; then
		print_yazi_compatibility_error
		return 1
	fi
	if [[ ! -f "$config_home/package.toml" ]]; then
		printf 'Yazi package lockfile is missing: %s/package.toml\n' "$config_home" >&2
		return 1
	fi
	# Record both the lockfile and the deployed trees. A missing or modified
	# plugin must be repaired even when package.toml itself has not changed.
	if [[ -f "$state_file" ]] &&
		fingerprint=$(_yazi_package_fingerprint "$config_home") &&
		[[ "$fingerprint" == "$(<"$state_file")" ]]; then
		echo 'Locked Yazi packages are already installed.'
		return 0
	fi

	echo "Installing locked Yazi packages from $config_home/package.toml"
	YAZI_CONFIG_HOME="$config_home" ya pkg install || return 1
	_record_yazi_package_state "$config_home" "$state_file"
}
