#!/bin/bash
# GPU kernel options, applied after the HDMI project's config.sh.
# Run from the kernel source directory:  ./config-gpu.sh .config   (then: make olddefconfig)
set -euo pipefail
C=${1:-.config}
cfg() { scripts/config --file "$C" "$@"; }

# Its own version suffix, so it installs next to the HDMI kernel
cfg --set-str LOCALVERSION "-jh7110gpu"

# The JH7110's U74 cores have no Svpbmt, but the chip maps all memory a second time, uncached.
# This errata (patch 0028) uses that alias for uncached mappings, which the GPU driver needs:
# its buffers are shared with user space, which can't flush CPU caches on these cores.
cfg --enable ERRATA_SIFIVE_XPBMTUC
# As in the linux-drm-jh7110 config the GPU patches were tested with
cfg --enable STARFIVE_STARLINK_CACHE

# The PowerVR (drm/imagination) driver, as a module
cfg --module DRM_POWERVR
