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

# Ubuntu's initramfs loads raid456, which loads async_tx. With ASYNC_TX_DMA, async_tx claims every
# shareable DMA channel at load time (dmaengine_get), so the I2S and PWM-DAC sound drivers and the
# crypto engine get none and never probe. Without it, RAID parity is computed by the CPU, as it
# already is on this board, which has no DMA engine that offloads it.
cfg --disable ASYNC_TX_DMA
