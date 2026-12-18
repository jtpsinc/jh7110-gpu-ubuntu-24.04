#!/bin/bash
# Build the GPU kernel for the StarFive VisionFive 2 (JH7110) on Ubuntu 24.04: the HDMI kernel
# from jh7110-hdmi-ubuntu-24.04 plus the PowerVR GPU patches and this project's own patches
# (HDMI audio, display memory).
# Runs on the board itself, as a normal user (no sudo). Takes about 7-8 hours on the JH7110.
# Output: linux-image-*.deb (and headers/libc-dev packages) in $WORK.
#
# Settings (environment variables):
#   HDMI        the HDMI kernel project   (default: jh7110-hdmi-ubuntu-24.04 next to this project)
#   TAG         kernel tag to build       (default v7.4-rc7, the one the HDMI patches are for)
#   WORK        build directory           (default ~/jh7110-gpu-build)
#   BASECONFIG  config to start from      (default: the newest Ubuntu /boot/config-*-generic)
#   PREPARE_ONLY=1  stop after applying the patches and writing .config (a few minutes), to check
#               them before the long build; run again without it to build
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/sources.sh"
HDMI=${HDMI:-$(dirname "$HERE")/jh7110-hdmi-ubuntu-24.04}
TAG=${TAG:-v7.4-rc7}
WORK=${WORK:-$HOME/jh7110-gpu-build}
BASECONFIG=${BASECONFIG:-$( (ls -v /boot/config-*-generic 2>/dev/null || true) | tail -n 1)}
BASECONFIG=${BASECONFIG:-/boot/config-$(uname -r)}

if [ ! -x "$HDMI/config.sh" ] || ! ls "$HDMI"/patches/*.mbx >/dev/null 2>&1; then
  echo "The HDMI kernel project was not found at $HDMI. Clone it next to this one:"
  echo "  git clone https://github.com/jtpsinc/jh7110-hdmi-ubuntu-24.04 \"$HDMI\""
  echo "or set HDMI=<its directory>."
  exit 1
fi
missing=""
for t in git make gcc bc bison flex dpkg-buildpackage pahole zstd lz4 openssl curl; do command -v "$t" >/dev/null || missing="$missing $t"; done
[ -f /usr/include/libelf.h ] || missing="$missing libelf-dev"
[ -f /usr/include/openssl/ssl.h ] || missing="$missing libssl-dev"
[ -z "$missing" ] || { echo "Missing build tools:$missing (see the HDMI project's README for the apt-get line)"; exit 1; }
[ -f "$BASECONFIG" ] || { echo "Base config $BASECONFIG not found"; exit 1; }

mkdir -p "$WORK"
cd "$WORK"
echo "== downloading the GPU patches (each is checked against its pinned checksum)"
fetch_patches linux-7.4-patches "$WORK/patches-kernel"
if [ ! -d linux/.git ]; then
  echo "== downloading Linux $TAG from kernel.org"
  git clone --depth 1 --branch "$TAG" https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git linux
fi
cd linux
# The branch is named after this project's patch set, so a source tree prepared by an older version
# of this script gets a fresh branch from $TAG instead of mixing old and new patches.
BRANCH=jh7110-gpu-2
if ! git rev-parse -q --verify "refs/heads/$BRANCH" >/dev/null; then
  git checkout -q -b "$BRANCH" "$TAG"
  for m in "$HDMI"/patches/*.mbx "$WORK"/patches-kernel/*.patch "$HERE"/patches/*.patch; do
    echo "== applying $(basename "$m")"
    git -c user.name=jh7110-gpu -c user.email=jh7110-gpu@localhost am -q "$m"
  done
fi

echo "== configuring ($BASECONFIG + the HDMI project's config.sh + config-gpu.sh)"
cp "$BASECONFIG" .config
"$HDMI/config.sh" .config
"$HERE/config-gpu.sh" .config
make olddefconfig >/dev/null
if [ "${PREPARE_ONLY:-0}" = 1 ]; then
  echo "== prepared $WORK/linux for $(make -s LOCALVERSION= kernelrelease) (PREPARE_ONLY=1, not building)"
  exit 0
fi
PKGVER=$(make -s kernelversion | sed 's/-rc/~rc/')-2jh7110gpu
echo "== building $(make -s LOCALVERSION= kernelrelease), started $(date)"
# KBUILD_BUILD_USER/HOST keep this machine's user and host name out of the kernel's version string
nice -n 5 make -j"$(nproc)" LOCALVERSION= KDEB_PKGVERSION="$PKGVER" DPKG_FLAGS=-d \
  KBUILD_BUILD_USER=jh7110-gpu KBUILD_BUILD_HOST=build bindeb-pkg
echo "== finished $(date)"
ls -la "$WORK"/*.deb
