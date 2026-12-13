#!/bin/sh
# Build x86_64 OVMF with pointer support and copy it to ../bios64.bin:
#   PS/2 mouse                   Simple Pointer Protocol    (QEMU: always present)
#   USB mouse                    Simple Pointer Protocol    (QEMU: -device usb-mouse)
#   USB tablet or touchscreen    Absolute Pointer Protocol  (QEMU: -device usb-tablet)
#
# Usage: ovmf/build_ovmf.sh [build-dir]
#   build-dir: where EDK2 is cloned and built, needs a few GB
#              (default: ${XDG_CACHE_HOME:-$HOME/.cache}/ovmf-build)
# Environment:
#   EDK2_TAG    EDK2 release to build (default: edk2-stable202611)
#   BUILD_TYPE  RELEASE, DEBUG or NOOPT (default: RELEASE)
#
# Needs git, gcc, make, nasm, iasl, python3 and the libuuid headers:
#   Alpine:        apk add build-base git nasm iasl util-linux-dev python3
#   Debian/Ubuntu: apt install build-essential git nasm iasl uuid-dev python3

set -eu

here=$(cd "$(dirname "$0")" && pwd)
tag=${EDK2_TAG:-edk2-stable202611}
type=${BUILD_TYPE:-RELEASE}
work=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/ovmf-build}
edk2=$work/edk2

for tool in git gcc make nasm iasl python3; do
    command -v $tool >/dev/null || { echo "Missing build tool: $tool" >&2; exit 1; }
done

# Get a clean EDK2 tree at $tag. Untracked files (BaseTools binaries, Build/) are kept,
# so rebuilds are incremental.
if [ -d "$edk2/.git" ]; then
    git -C "$edk2" fetch --depth 1 origin tag "$tag"
    git -C "$edk2" checkout -q -f "$tag"
    git -C "$edk2" reset -q --hard
else
    mkdir -p "$work"
    git clone --depth 1 --branch "$tag" https://github.com/tianocore/edk2 "$edk2"
fi
git -C "$edk2" submodule update --init --depth 1 --jobs 8

# Copy the one line in $file that contains $old, with $old replaced by $new, and insert
# the copy after it. That keeps the line's indentation, "INF" prefix and CRLF ending.
add_line_after() {
    file=$edk2/$1 old=$2 new=$3
    awk -v old="$old" -v new="$new" '
        { print }
        (i = index($0, old)) { n++; print substr($0, 1, i - 1) new substr($0, i + length(old)) }
        END { exit n != 1 }
    ' "$file" > "$file.tmp" || { rm -f "$file.tmp"; echo "$1: expected exactly one line containing $old" >&2; exit 1; }
    mv "$file.tmp" "$file"
}

# Add the PS/2 mouse driver, and the USB mouse and absolute pointer drivers. On a boot-protocol
# USB mouse, UsbMouseDxe wins over UsbMouseAbsolutePointerDxe, which has a lower driver version.
add_line_after OvmfPkg/OvmfPkgX64.dsc                    Ps2KeyboardDxe/Ps2KeyboardDxe.inf Ps2MouseDxe/Ps2MouseDxe.inf
add_line_after OvmfPkg/OvmfPkgX64.fdf                    Ps2KeyboardDxe/Ps2KeyboardDxe.inf Ps2MouseDxe/Ps2MouseDxe.inf
for inc in OvmfPkg/Include/Dsc/UsbComponents.dsc.inc OvmfPkg/OvmfPkgX64.fdf; do
    add_line_after $inc UsbKbDxe/UsbKbDxe.inf       UsbMouseDxe/UsbMouseDxe.inf
    add_line_after $inc UsbMouseDxe/UsbMouseDxe.inf UsbMouseAbsolutePointerDxe/UsbMouseAbsolutePointerDxe.inf
done

# Source changes, one per patch file:
#   sio-ps2-mouse.patch:       OVMF's SuperIO driver only exposes the PS/2 keyboard. Add the
#                              mouse, or Ps2MouseDxe never finds a device to bind to.
#   shell-boot-fallback.patch: boot the built-in UEFI Shell when nothing else boots, as older
#                              OVMF did. Newer OVMF only lists it in the Boot Manager menu.
#   usb-tablet-absolute-pointer.patch: UsbMouseAbsolutePointerDxe only takes boot-protocol mice
#                              and fakes absolute positions from their motion. Also take HID
#                              devices that report absolute X/Y, and read them as they are.
for patch in "$here"/*.patch; do
    git -C "$edk2" apply "$patch"
done

cd "$edk2"
make -C BaseTools -j "$(nproc)"
set +u  # edksetup.sh reads unset variables
. ./edksetup.sh --reconfig
set -u
build -a X64 -t GCC -b "$type" -p OvmfPkg/OvmfPkgX64.dsc -n "$(nproc)"
cp "Build/OvmfX64/${type}_GCC/FV/OVMF.fd" "$here/../bios64.bin"
echo "Wrote $here/../bios64.bin"
