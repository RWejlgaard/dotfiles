#!/bin/bash
set -euo pipefail

# Runs gentoo-clean and gentoo-check-update against a fake EFI partition,
# package database, emerge, genlop and sudo. Works on any Linux, without root.

BIN="$(cd "$(dirname "${BASH_SOURCE[0]}")/../config/sets/gentoo/bin" && pwd)"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

OLD=6.18.68-gentoo-dist
NEW=7.3.11-gentoo-dist
OLD_PKG="=sys-kernel/gentoo-kernel-6.18.68"
NEW_PKG="=sys-kernel/gentoo-kernel-7.3.11"

export EFI_COPY_ESP=$TMP/esp GENTOO_PKG_DB=$TMP/db
mkdir -p "$TMP/bin" "$EFI_COPY_ESP"
for version in "$OLD" "$NEW"; do
    dir=$GENTOO_PKG_DB/sys-kernel/gentoo-kernel-${version%-gentoo-dist}
    mkdir -p "$dir"
    echo "dir /lib/modules/$version" > "$dir/CONTENTS"
done

cat > "$TMP/bin/sudo" <<'EOF'
#!/bin/sh
exec "$@"
EOF
cat > "$TMP/bin/genlop" <<'EOF'
#!/bin/sh
cat
EOF
# Prints $PLAN when pretending
cat > "$TMP/bin/emerge" <<'EOF'
#!/bin/sh
case " $* " in
    *" --pretend "* | *" -vuDNp "*) printf '%s\n' "$PLAN"; exit "${EMERGE_STATUS:-0}" ;;
    *) echo "REAL RUN: $*" ;;
esac
EOF
chmod +x "$TMP/bin/"*
export PATH=$TMP/bin:$PATH

# kernel_image FILE VERSION: the version string sits 512 bytes past the offset
# stored at byte 526, as in a real x86 kernel
kernel_image() {
    {
        head -c 526 /dev/zero
        printf '\000\002' # 0x200
        head -c 496 /dev/zero
        printf '%s (builder)\0' "$2"
        head -c 128 /dev/zero
    } > "$1"
}

failed=0
# check NAME WANTED_STATUS WANTED_TEXT: compares with $status and $output
check() {
    if [[ $status == "$2" && $output == *"$3"* ]]; then
        echo "ok: $1"
    else
        printf 'FAILED: %s (status %s, wanted %s and "%s")\n%s\n' "$1" "$status" "$2" "$3" "$output"
        failed=1
    fi
}

# clean DEFAULT FALLBACK RUNNING ANSWER SELECTED
clean() {
    kernel_image "$EFI_COPY_ESP/vmlinuz.efi" "$1"
    kernel_image "$EFI_COPY_ESP/vmlinuz-old.efi" "$2"
    touch "$EFI_COPY_ESP/initramfs.img" "$EFI_COPY_ESP/initramfs-old.img"
    status=0
    output=$(PLAN="All selected packages: $5" EFI_COPY_RUNNING=$3 \
        "$BIN/gentoo-clean" <<<"$4" 2>&1) || status=$?
    output+=$'\n'"files: $(cd "$EFI_COPY_ESP" && echo *)"
}
ALL="files: initramfs-old.img initramfs.img vmlinuz-old.efi vmlinuz.efi"

clean "$NEW" "$OLD" "$NEW" y "$OLD_PKG"
check "clean: accepting removes the fallback" 0 "files: initramfs.img vmlinuz.efi"
check "clean: accepting goes on to depclean" 0 "REAL RUN: --ask --depclean"
clean "$NEW" "$OLD" "$NEW" n "$OLD_PKG"
check "clean: declining refuses" 1 "Refusing: sys-kernel/gentoo-kernel-6.18.68"
check "clean: declining keeps the files" 1 "$ALL"
clean "$NEW" "$OLD" "$OLD" y "$OLD_PKG"
check "clean: running the fallback refuses" 1 "$ALL"
clean "$OLD" "$OLD" "$NEW" y "$OLD_PKG"
check "clean: default entry still old refuses" 1 "$ALL"
clean "$NEW" "$OLD" "$NEW" y "$OLD_PKG $NEW_PKG"
check "clean: running kernel selected refuses" 1 "$ALL"
clean "$NEW" "$OLD" "$NEW" y "=app-misc/foo-1"
check "clean: other packages leave the fallback" 0 "$ALL"

# updates PLAN [EMERGE_STATUS]
updates() {
    status=0
    output=$(PLAN=$1 EMERGE_STATUS=${2:-0} "$BIN/gentoo-check-update" 2>&1) || status=$?
}

updates "Total: 0 packages"
check "check-update: nothing pending" 0 "System is up to date."
updates "[ebuild     U  ] app-shells/fzf-2 [1]"
check "check-update: shows pending updates" 0 "app-shells/fzf-2"
updates $'WARNING: One or more updates/rebuilds have been skipped due to a dependency conflict:\n\nmedia-video/ffmpeg:0\n'
check "check-update: lists held back updates" 0 $'conflicts:\n  media-video/ffmpeg:0'
updates "broken" 1
check "check-update: emerge failing is an error" 1 "emerge --pretend failed"

exit "$failed"
