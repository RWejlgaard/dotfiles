#!/bin/bash
set -euo pipefail

# Installs 95-efi-copy.install into /etc/kernel/install.d, where
# kernel-install runs it for every kernel added or removed. It copies the new
# kernel and initramfs to the EFI partition, so an upgrade needs nothing more
# than the usual emerge.

if [ ! -f /etc/gentoo-release ]; then
    echo "Warning: /etc/gentoo-release not found (not a Gentoo system?); skipping Gentoo settings." >&2
    exit 0
fi

# Without kernel-install, installkernel never looks in install.d, and the hook
# would silently do nothing.
if ! command -v kernel-install >/dev/null 2>&1; then
    echo "Warning: kernel-install not found (sys-kernel/installkernel needs USE=\"systemd dracut\"); skipping the EFI copy hook." >&2
    exit 0
fi

SET_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK=/etc/kernel/install.d/95-efi-copy.install

# A root-owned copy rather than a symlink: this runs as root on every kernel
# install, so it shouldn't be writable by a normal user.
sudo install -D -o root -g root -m 755 "$SET_DIR/95-efi-copy.install" "$HOOK"

echo "Installed $HOOK"
