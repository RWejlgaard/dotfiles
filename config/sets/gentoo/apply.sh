#!/bin/bash
set -euo pipefail

# Sets up the parts of the Gentoo set that live outside $HOME:
#   - the tools the gentoo-* commands need
#   - membership of the portage group, so the tmux emerge gadget can read
#     /var/log/emerge.log
#   - gentoo-sync.timer, which syncs the repositories once a day
#   - 95-efi-copy.install in /etc/kernel/install.d, where kernel-install runs it
#     for every kernel added or removed. It copies the new kernel and initramfs
#     to the EFI partition, so an upgrade needs nothing more than the usual
#     emerge.

if [ ! -f /etc/gentoo-release ]; then
    echo "Warning: /etc/gentoo-release not found (not a Gentoo system?); skipping Gentoo settings." >&2
    exit 0
fi

SET_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

missing=()
command -v fzf >/dev/null 2>&1 || missing+=(app-shells/fzf)
command -v qsearch >/dev/null 2>&1 || missing+=(app-portage/portage-utils)
command -v equery >/dev/null 2>&1 || missing+=(app-portage/gentoolkit)
command -v genlop >/dev/null 2>&1 || missing+=(app-portage/genlop)
if [ "${#missing[@]}" -gt 0 ]; then
    sudo emerge --noreplace "${missing[@]}" ||
        echo "Warning: couldn't install ${missing[*]}; some gentoo-* commands won't work." >&2
fi

# id with a name reads the group database, so this doesn't repeat itself when
# the current session predates the change.
user=$(id -un)
if ! id -nG "$user" | grep -qw portage; then
    if sudo usermod -aG portage "$user"; then
        echo "Added $user to the portage group; log in again and restart tmux for it to take effect."
    else
        echo "Warning: couldn't add $user to the portage group; the tmux emerge gadget won't show." >&2
    fi
fi

# Everything below is a root-owned copy rather than a symlink: it runs as root,
# so it shouldn't be writable by a normal user.
if [ -d /run/systemd/system ]; then
    for unit in gentoo-sync.service gentoo-sync.timer; do
        sudo install -D -o root -g root -m 644 "$SET_DIR/systemd/$unit" "/etc/systemd/system/$unit"
    done
    sudo systemctl daemon-reload
    sudo systemctl enable --now gentoo-sync.timer
    echo "Enabled gentoo-sync.timer"
else
    echo "Warning: systemd is not running; skipping the daily sync timer." >&2
fi

# Without kernel-install, installkernel never looks in install.d, and the hook
# would silently do nothing.
if ! command -v kernel-install >/dev/null 2>&1; then
    echo "Warning: kernel-install not found (sys-kernel/installkernel needs USE=\"systemd dracut\"); skipping the EFI copy hook." >&2
    exit 0
fi

HOOK=/etc/kernel/install.d/95-efi-copy.install
sudo install -D -o root -g root -m 755 "$SET_DIR/95-efi-copy.install" "$HOOK"

echo "Installed $HOOK"
