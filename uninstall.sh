#!/bin/sh
# uninstall.sh - Uninstall macos-ts4-container-utils
#
# Copyright (c) 2026 S David — MIT License, NO WARRANTY, NO SUPPORT.
# Support is provided solely through open-sourcing this toolkit.
#
# Removes symlinks from all $PATH directories and deletes the install directory.
#
# Usage: ./uninstall.sh

INSTALL_DIR="${HOME}/.local/share/macos-ts4-container-utils"
SCRIPT_NAMES="ts4-pycomp37 ts4-pydecomp37 ts4-package ts4-inspect ts4-shell"

echo "Uninstalling macos-ts4-container-utils..."
echo ""

# --- Remove symlinks from all $PATH directories ---
removed_links=0
SAVE_IFS="$IFS"
IFS=":"
for dir in $PATH; do
    IFS="$SAVE_IFS"
    [ -z "$dir" ] && continue
    for name in $SCRIPT_NAMES; do
        if [ -L "$dir/$name" ]; then
            target=$(readlink "$dir/$name")
            case "$target" in
                *macos-ts4-container-utils*)
                    rm -f "$dir/$name"
                    echo "  Removed symlink: $dir/$name"
                    removed_links=$((removed_links + 1))
                    ;;
            esac
        fi
    done
done
IFS="$SAVE_IFS"

if [ "$removed_links" -eq 0 ]; then
    echo "  No symlinks found in \$PATH."
fi

# --- Remove install directory ---
if [ -d "$INSTALL_DIR" ]; then
    rm -rf "$INSTALL_DIR"
    echo "  Removed: $INSTALL_DIR"
else
    echo "  Install directory not found: $INSTALL_DIR"
fi

echo ""
echo "Uninstall complete."
echo ""
echo "Note: The ts4builder container image is not removed."
echo "To remove it, run:"
echo "  container image rm ts4builder    (Apple container)"
echo "  podman rmi ts4builder            (podman)"
echo "  docker rmi ts4builder            (docker)"
