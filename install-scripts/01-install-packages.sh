#!/bin/bash
set -e # exit on error

exclude() {
    # shellcheck disable=SC2207 # word-splitting the filtered list is intended
    PACKAGES=( $(printf '%s\n' "${PACKAGES[@]}" | grep -vxE "$(IFS='|'; echo "$*")") )
}

# swap a package name, matching the whole name so that replacing "git"
# leaves "lazygit" alone
replace() {
    local i
    for i in "${!PACKAGES[@]}"; do
        if [ "${PACKAGES[$i]}" == "$1" ]; then
            PACKAGES[i]="$2"
        fi
    done
}

PACKAGES=(
  "tmux"
  "neovim"
  "git"
  "fish"
  "curl"
  "bat"
  "go"
  "eza"
  "ripgrep"
  "lazygit"
)

# if MacOS install Homebrew
if [ "$(uname)" == "Darwin" ]; then
    if ! command -v brew >/dev/null 2>&1; then
        /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    fi
    # install packages
    brew install "${PACKAGES[@]}"
fi

# if Arch install
if [ -f /etc/arch-release ]; then
    # install yay
    if ! command -v yay >/dev/null 2>&1 && [ "$EUID" -ne 0 ]; then
        sudo pacman -S --needed --noconfirm base-devel
        rm -rf yay
        git clone https://aur.archlinux.org/yay.git
        cd yay
        makepkg -si --noconfirm
        cd ..
        rm -rf yay
    fi

    # install packages
    sudo pacman -S --needed --noconfirm "${PACKAGES[@]}"

    # cronie provides the cron daemon + crontab, needed for the hourly
    # pacman sync job set up in 07-last-touches.sh
    sudo pacman -S --needed --noconfirm cronie
fi

# if debian or ubuntu install
if [ -f /etc/debian_version ]; then
    # replace "go" with "golang" for debian
    replace go golang
    exclude lazygit

    # install packages
    export DEBIAN_FRONTEND=noninteractive
    sudo apt update
    sudo apt install -y "${PACKAGES[@]}"
fi

# if Alpine install
if [ -f /etc/alpine-release ]; then
    # install packages
    sudo apk add "${PACKAGES[@]}"
fi

# if freebsd install
if [ "$(uname)" == "FreeBSD" ]; then
    # install packages
    sudo pkg install -y "${PACKAGES[@]}"
fi

# if RHEL/CentOS/Fedora install
if [ -f /etc/redhat-release ]; then
    exclude curl lazygit

    # install packages
    sudo dnf install -y "${PACKAGES[@]}"

    # 07-last-touches.sh needs chsh, which minimal images don't ship. It
    # moved from util-linux-user into util-linux in Fedora 45, so ask dnf
    # for the file rather than a package name.
    sudo dnf install -y /usr/bin/chsh
fi

# if Gentoo
if [ -f /etc/gentoo-release ]; then
    replace git dev-vcs/git
    # not in the main Gentoo repo
    exclude lazygit

    # without --noreplace, emerge rebuilds packages that are already installed
    sudo emerge --noreplace "${PACKAGES[@]}"
fi
