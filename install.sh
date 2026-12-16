#!/bin/bash
# Install the GPU kernel, the GPU firmware and the GPU Mesa, without making the GPU kernel the
# default.
#
#   sudo ./install.sh [build directory]        (default: ~/jh7110-gpu-build of the sudo user)
#
# - kernel: /boot/gpu plus /lib/modules/<version>, with its own GRUB entry ("... (GPU kernel)",
#   id "jh7110-gpu"). The default boot entry is left alone; the next boot (only) uses the GPU kernel.
# - firmware: /lib/firmware/powervr (downloaded from Imagination's repository, checksum-checked)
# - Mesa: the mesa-jh7110-gpu package, in /opt/jh7110-gpu only, plus the gpu-run command
# Undo with: sudo ./uninstall.sh
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/sources.sh"
[ "$(id -u)" = 0 ] || { echo "Run this with sudo."; exit 1; }
USERHOME=$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)
WORK=${1:-$USERHOME/jh7110-gpu-build}
KDEB=$( (ls -v "$WORK"/linux-image-*jh7110gpu*_riscv64.deb 2>/dev/null || true) | grep -v -- '-dbg_' | tail -n 1)
MDEB=$( (ls -v "$WORK"/mesa-jh7110-gpu_*_riscv64.deb 2>/dev/null || true) | tail -n 1)
[ -n "$KDEB" ] || { echo "No GPU kernel package (linux-image-*jh7110gpu*.deb) in $WORK: run build-kernel.sh first."; exit 1; }
[ -n "$MDEB" ] || { echo "No Mesa package (mesa-jh7110-gpu_*.deb) in $WORK: run build-mesa.sh first."; exit 1; }
PKG=$(dpkg-deb -f "$KDEB" Package)
KVER=${PKG#linux-image-}

DIR=/boot/gpu
DTB=jh7110-starfive-visionfive-2-v1.3b.dtb
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "== GPU firmware"
download "$FW_BASE/powervr/$FW_NAME" "$TMP/$FW_NAME" "$FW_SHA256"
curl -fsSL --retry 3 -o "$TMP/LICENSE.powervr" "$FW_BASE/LICENSE.powervr"
install -D -m644 "$TMP/$FW_NAME" "/lib/firmware/powervr/$FW_NAME"
install -D -m644 "$TMP/LICENSE.powervr" /usr/share/doc/jh7110-gpu/LICENSE.powervr
# If the GPU driver ends up in an initramfs, its firmware has to be there too
cat > /etc/initramfs-tools/hooks/jh7110-gpu-firmware <<EOF
#!/bin/sh
# Added by jh7110-gpu-ubuntu install.sh
[ "\$1" = prereqs ] && exit 0
. /usr/share/initramfs-tools/hook-functions
[ -f /lib/firmware/powervr/$FW_NAME ] && copy_file firmware /lib/firmware/powervr/$FW_NAME
exit 0
EOF
chmod 755 /etc/initramfs-tools/hooks/jh7110-gpu-firmware

echo "== Mesa: $(basename "$MDEB")"
cp "$MDEB" "$TMP/"
apt-get install -y --no-install-recommends "$TMP/$(basename "$MDEB")"

if [ -d /etc/lightdm ]; then
  echo "== desktop: X server draws with the GPU when the GPU kernel is running"
  install -D -m755 "$HERE/files/jh7110-gpu-xserver" /usr/local/bin/jh7110-gpu-xserver
  install -D -m644 "$HERE/files/20-jh7110-gpu-display.conf" /etc/X11/jh7110-gpu.conf.d/20-jh7110-gpu-display.conf
  install -D -m644 "$HERE/files/60-jh7110-gpu.conf" /etc/lightdm/lightdm.conf.d/60-jh7110-gpu.conf
fi

echo "== unpacking kernel $KVER"
dpkg-deb -x "$KDEB" "$TMP/k"
MODSRC=""
for d in "$TMP/k/lib/modules/$KVER" "$TMP/k/usr/lib/modules/$KVER"; do [ -d "$d" ] && MODSRC=$d; done
[ -n "$MODSRC" ] || { echo "no modules found in the package"; exit 1; }
DTBSRC=$(find "$TMP/k" -name "$DTB" | head -n 1)
[ -n "$DTBSRC" ] || { echo "$DTB not found in the package"; exit 1; }

echo "== installing modules to /lib/modules/$KVER"
rm -rf "/lib/modules/$KVER"
cp -a "$MODSRC" /lib/modules/
depmod -a "$KVER"

echo "== installing kernel, device tree and initramfs to $DIR"
mkdir -p "$DIR"
cp "$TMP/k/boot/vmlinuz-$KVER" "$DIR/vmlinuz"
cp "$TMP/k/boot/config-$KVER" "$DIR/config"
cp "$TMP/k/boot/System.map-$KVER" "$DIR/System.map" 2>/dev/null || true
cp "$DTBSRC" "$DIR/$DTB"
echo "$KVER" > "$DIR/version"
# Same screen mode as the HDMI kernel, if one was set there
[ -f "$DIR/cmdline" ] || [ ! -f /boot/hdmi/cmdline ] || cp /boot/hdmi/cmdline "$DIR/cmdline"
# mkinitramfs reads /boot/config-<version> to check the initramfs compression is supported
cp "$TMP/k/boot/config-$KVER" "/boot/config-$KVER"
mkinitramfs -o "$DIR/initrd.img" "$KVER"

echo "== adding the GRUB entry"
cat > /etc/grub.d/43_jh7110_gpu <<'EOF'
#!/bin/sh
# GRUB entry for the JH7110 GPU kernel in /boot/gpu (added by jh7110-gpu-ubuntu install.sh)
set -e
D=/boot/gpu
[ -f "$D/vmlinuz" ] && [ -f "$D/initrd.img" ] || exit 0
. /usr/share/grub/grub-mkconfig_lib
KVER=$(cat "$D/version" 2>/dev/null || echo unknown)
# Optional extra kernel options for this kernel only, e.g. video=HDMI-A-1:1920x1080@60
EXTRA=$(cat "$D/cmdline" 2>/dev/null || true)
P=$(make_system_path_relative_to_its_root "$D")
ROOTUUID=$(findmnt -n -o UUID /)
echo "Found GPU kernel: $KVER" >&2
cat <<ENTRY
menuentry 'Ubuntu, with Linux $KVER (GPU kernel)' --id jh7110-gpu {
$(prepare_grub_to_access_device "$(grub-probe --target=device "$D")" | sed 's/^/	/')
	echo	'Loading Linux $KVER ...'
	linux	$P/vmlinuz root=UUID=$ROOTUUID ro $GRUB_CMDLINE_LINUX $GRUB_CMDLINE_LINUX_DEFAULT console=tty0 console=ttyS0,115200n8 $EXTRA
	echo	'Loading initial ramdisk ...'
	initrd	$P/initrd.img
	echo	'Loading device tree ...'
	devicetree	$P/jh7110-starfive-visionfive-2-v1.3b.dtb
}
ENTRY
EOF
chmod 755 /etc/grub.d/43_jh7110_gpu
update-grub

echo "== the new GRUB entry"
awk '/--id jh7110-gpu/,/^}/' /boot/grub/grub.cfg
grub-reboot jh7110-gpu
echo
echo "Installed. The next boot (only) uses the GPU kernel; after that, the default kernel is used again."
echo "To boot it: sudo poweroff, then unplug and replug the power (a warm reboot may not find the SD card)."
echo "INSTALL DONE"
