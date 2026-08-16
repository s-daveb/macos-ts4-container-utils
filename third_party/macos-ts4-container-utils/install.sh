#!/bin/sh
# install.sh - Install macos-ts4-container-utils
#
# Copyright (c) 2026 S David — MIT License, NO WARRANTY, NO SUPPORT.
# Support is provided solely through open-sourcing this toolkit.
#
# Copies scripts and library files to ~/.local/share/macos-ts4-container-utils/,
# then creates symlinks in a user-specified $PATH directory.
#
# Usage: ./install.sh [symlink_dir]
#   If symlink_dir is not provided, you will be prompted to enter one.

set -e

INSTALL_DIR="${HOME}/.local/share/macos-ts4-container-utils"
SCRIPT_NAMES="ts4-pycomp37 ts4-pydecomp37 ts4-package ts4-inspect ts4-shell"

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)

echo "macos-ts4-container-utils installer"
echo "===================================="
echo ""

# --- Copy files to install directory ---
echo "Installing to: $INSTALL_DIR"
mkdir -p "$INSTALL_DIR/libexec" "$INSTALL_DIR/lib"
cp "$SCRIPT_DIR/libexec/"* "$INSTALL_DIR/libexec/"
cp "$SCRIPT_DIR/lib/"* "$INSTALL_DIR/lib/"
chmod +x "$INSTALL_DIR/libexec/"*
echo "  Installed 4 scripts and library files."
echo ""

# --- Determine symlink directory ---
SYMLINK_DIR="${1:-}"

if [ -z "$SYMLINK_DIR" ]; then
    echo "The following commands need to be accessible from your \$PATH:"
    for name in $SCRIPT_NAMES; do
        echo "  $name"
    done
    echo ""
    echo "Directories currently in your \$PATH:"
    echo "$PATH" | tr ':' '\n' | grep -v '^$' | sed 's/^/  /'
    echo ""
    printf "Enter a directory in your \$PATH for symlinks: "
    read SYMLINK_DIR
    echo ""
fi

if [ -z "$SYMLINK_DIR" ]; then
    echo "Error: No directory specified. Files installed to $INSTALL_DIR but no symlinks created." >&2
    echo "Run: ./install.sh /usr/local/bin  (or your preferred \$PATH dir)" >&2
    exit 1
fi

if [ ! -d "$SYMLINK_DIR" ]; then
    echo "Error: Directory does not exist: $SYMLINK_DIR" >&2
    exit 1
fi

# --- Create symlinks ---
for name in $SCRIPT_NAMES; do
    if [ -e "$SYMLINK_DIR/$name" ] || [ -L "$SYMLINK_DIR/$name" ]; then
        echo "  Replacing existing: $SYMLINK_DIR/$name"
        rm -f "$SYMLINK_DIR/$name"
    fi
    ln -s "$INSTALL_DIR/libexec/$name" "$SYMLINK_DIR/$name"
    echo "  Linked: $SYMLINK_DIR/$name -> $INSTALL_DIR/libexec/$name"
done

echo ""
echo "Installation complete!"
echo ""
echo "The ts4builder container image will be built on first run."
echo "Verify with:"
echo "  ts4-pycomp37 --help"
echo "  ts4-pydecomp37 --help"
echo "  ts4-package --help"
echo "  ts4-inspect --help"
