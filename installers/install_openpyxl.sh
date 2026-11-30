#!/usr/bin/env bash

# openpyxl must import under `python3 -I`, which ignores the user site
# directory, so it goes into the active interpreter's own site-packages.
# Linux catalogs use the distribution package instead of this installer.
install_openpyxl() {
    local os
    os=$(dotfiles_os) || return 1
    if [[ "$os" != macos ]]; then
        printf 'The direct openpyxl installer is unsupported on %s\n' "$os" >&2
        return 1
    fi
    command -v python3 >/dev/null 2>&1 || {
        echo "python3 is required to install openpyxl" >&2
        return 1
    }

    # A Python minor upgrade starts with empty site-packages, so probe the
    # import rather than a marker file.
    python3 -I -c 'import openpyxl' >/dev/null 2>&1 && return 0

    echo "Installing openpyxl..."
    python3 -m pip install --break-system-packages --disable-pip-version-check openpyxl || return 1
    python3 -I -c 'import openpyxl' >/dev/null 2>&1 || {
        echo "openpyxl is not importable by python3 -I after installation" >&2
        return 1
    }
}

remove_openpyxl() {
    local os
    os=$(dotfiles_os) || return 1
    if [[ "$os" != macos ]]; then
        printf 'The direct openpyxl remover is unsupported on %s\n' "$os" >&2
        return 1
    fi
    command -v python3 >/dev/null 2>&1 || { echo "python3 is required to remove openpyxl" >&2; return 1; }
    python3 -I -c 'import openpyxl' >/dev/null 2>&1 || return 0
    echo "Removing openpyxl..."
    python3 -m pip uninstall --yes --break-system-packages --disable-pip-version-check openpyxl </dev/null || return 1
    if python3 -I -c 'import openpyxl' >/dev/null 2>&1; then
        echo "openpyxl is still importable by python3 -I after removal" >&2
        return 1
    fi
}
