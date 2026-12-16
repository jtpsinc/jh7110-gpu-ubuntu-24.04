#!/bin/bash
# Remove everything install.sh added: the GPU kernel and its GRUB entry, the GPU firmware and the
# GPU Mesa. The HDMI kernel, Ubuntu's kernels and Ubuntu's Mesa are left alone.
#
#   sudo ./uninstall.sh
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/sources.sh"
[ "$(id -u)" = 0 ] || { echo "Run this with sudo."; exit 1; }
DIR=/boot/gpu
KVER=$(cat "$DIR/version" 2>/dev/null || true)
if [ -n "$KVER" ] && [ "$(uname -r)" = "$KVER" ]; then
  echo "The GPU kernel is running now. Boot another kernel first, then run this again."
  exit 1
fi

# If the GPU kernel was made the default, go back to the HDMI kernel (or Ubuntu's default)
if grep -qs '^saved_entry=jh7110-gpu$' /boot/grub/grubenv; then
  if [ -f /etc/grub.d/42_jh7110_hdmi ]; then grub-set-default jh7110-hdmi; else grub-set-default 0; fi
  echo "== default boot entry set back to $(grub-editenv list | sed -n 's/^saved_entry=//p')"
fi

echo "== removing the GPU kernel"
rm -f /etc/grub.d/43_jh7110_gpu
rm -rf "$DIR"
if [ -n "$KVER" ]; then rm -rf "/lib/modules/$KVER"; rm -f "/boot/config-$KVER"; fi
update-grub

echo "== removing the desktop settings (back to the normal X server at the next login screen)"
rm -f /usr/local/bin/jh7110-gpu-xserver /etc/lightdm/lightdm.conf.d/60-jh7110-gpu.conf
rm -rf /etc/X11/jh7110-gpu.conf.d /etc/jh7110-gpu

echo "== removing the GPU Mesa"
if dpkg -s mesa-jh7110-gpu >/dev/null 2>&1; then apt-get purge -y mesa-jh7110-gpu; fi

echo "== removing the GPU firmware"
rm -f "/lib/firmware/powervr/$FW_NAME" /etc/initramfs-tools/hooks/jh7110-gpu-firmware
rmdir /lib/firmware/powervr 2>/dev/null || true
rm -rf /usr/share/doc/jh7110-gpu
echo "UNINSTALL DONE"
