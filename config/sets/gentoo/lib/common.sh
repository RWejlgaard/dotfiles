# shellcheck shell=bash
# Shared helpers for the gentoo-* commands in ../bin. Sourced, not run.

ESP=${EFI_COPY_ESP:-/boot/efi} # overridable for testing, as in 95-efi-copy
# shellcheck disable=SC2034 # used by the scripts sourcing this
RUNNING=${EFI_COPY_RUNNING:-$(uname -r)}

die() { echo "${0##*/}: $*" >&2; exit 1; }

confirm() {
    local reply
    read -r -p "$1 [y/N] " reply || return 1
    [[ $reply == [yY]* ]]
}

esp_mounted() { [[ -n ${EFI_COPY_ESP:-} ]] || mountpoint -q "$ESP"; }

# Version string embedded in an x86 kernel image (empty if unreadable). Same as
# in 95-efi-copy.install, which has to stay self-contained, plus sudo since the
# EFI partition is often only readable by root.
image_version() {
    local off
    off=$(sudo od -An -tu2 -j526 -N2 "$1" 2>/dev/null | tr -d ' ') || return 0
    [[ -n $off ]] || return 0
    sudo dd if="$1" bs=1 skip=$((off + 512)) count=128 2>/dev/null | tr '\0' ' ' | cut -d' ' -f1
}

# Run emerge without the laptop suspending halfway through a compile. The
# inhibitor is taken as root, so it also works over SSH.
emerge_awake() {
    sudo systemd-inhibit --what=sleep:handle-lid-switch --who="${0##*/}" \
        --why="emerge is running" emerge "$@"
}
