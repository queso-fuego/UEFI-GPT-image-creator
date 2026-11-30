#!/bin/sh

# Sendin' Out a TEST O S
qemu-system-x86_64 \
-drive format=raw,file=test.hdd \
-bios bios64.bin \
-m 256M \
-vga std \
-name TESTOS \
-machine q35 \
-usb \
-device usb-mouse \
-rtc base=localtime \
-net none

# For testing other drive physical/logical sizes; set the block sizes to match the
#   image's lba size (-l), e.g. for an image made with '-l 4096 -es 257'
#qemu-system-x86_64 \
#-bios bios64.bin \
#-vga std \
#-drive file=test.hdd,format=raw,if=none,id=disk1 \
#-device virtio-blk-pci,drive=disk1,physical_block_size=4096,logical_block_size=4096 \
#-net none

# For booting a hybrid ISO image (made with --iso) as a CD/DVD
#qemu-system-x86_64 \
#-bios bios64.bin \
#-vga std \
#-cdrom test.iso \
#-net none

