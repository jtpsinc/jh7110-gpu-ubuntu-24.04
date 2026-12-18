# GPU acceleration for the VisionFive 2 with Ubuntu 24.04

The StarFive JH7110 has an Imagination **PowerVR BXE-4-32** GPU, but neither Ubuntu 24.04's kernel
nor its Mesa can use it. This project builds the missing pieces on the board itself and installs
them **next to** what is already there:

- a **GPU kernel**: the HDMI kernel from
  [jh7110-hdmi-ubuntu-24.04](https://github.com/jtpsinc/jh7110-hdmi-ubuntu-24.04) plus 15
  community patches (the GPU in the device tree, PowerVR driver fixes, and a workaround for the
  JH7110's non-coherent memory) and 4 of this project's own (**sound over HDMI**, and a more
  reliable display-memory reservation). It gets its own GRUB entry; the HDMI kernel stays the
  default.
- **Mesa 26.3** with the PowerVR **Vulkan** driver and **OpenGL / OpenGL ES through Zink**
  (OpenGL on top of Vulkan), installed in `/opt/jh7110-gpu` only. Ubuntu's own Mesa is untouched.
- the GPU firmware from Imagination, and the **`gpu-run`** command that starts a program with the
  GPU Mesa.

With the GPU kernel running, the X server of the
[desktop](https://github.com/jtpsinc/jh7110-desktop-ubuntu-24.04) draws with the GPU, and programs
started with `gpu-run` get hardware OpenGL and Vulkan in normal windows. The GPU kernel also
plays sound through the HDMI cable, which the HDMI kernel doesn't; see [HDMI audio](#hdmi-audio).

> **Very experimental.** Mesa calls this GPU unsupported (you have to set
> `PVR_I_WANT_A_BROKEN_VULKAN_DRIVER=1` to use it) and its Vulkan driver is not conformant. The
> kernel patches are not in mainline Linux, and others using them have seen GPU hangs and board
> resets under heavy load. Keep the HDMI kernel as the default and expect rough edges.

## Status

Tested on a VisionFive 2 **v1.3B** (8 GB), Ubuntu 24.04.5, with the XFCE desktop from
jh7110-desktop-ubuntu-24.04 at 2560×1440@60.

| | |
|---|---|
| Builds on the board | ✅ kernel about 8½ hours, Mesa about 1¾ hours (both built at the same time) |
| GPU driver and firmware | ✅ `powervr` loads the firmware at boot |
| Vulkan | ✅ Vulkan 1.2 (`gpu-run vulkaninfo`), not conformant; `vkcube` about 50 fps in a window |
| OpenGL | ✅ OpenGL 3.2 and OpenGL ES 3.1 through Zink (`gpu-run glxinfo -B`); `glxgears` about 47 fps in a window |
| glmark2 (OpenGL ES, 800×600 window) | ✅ score **26**, no GPU errors: simple scenes 30–37 fps, `terrain` 3 fps |
| Straight on the display, no desktop (`kmscube`) | ✅ a steady 24 fps at 3840×2160@24, the refresh rate of that mode |
| Desktop | ✅ the X server draws with the GPU (glamor); the switch back to CPU drawing works too, see [The desktop](#the-desktop) |
| Desktop programs not started with `gpu-run` | unchanged: they still use Ubuntu's Mesa, which draws on the CPU |
| HDMI audio | ✅ stereo, 16 and 32 bit, 48 and 32 kHz, through a Samsung monitor's speakers; the desktop's volume control works with PipeWire, see [HDMI audio](#hdmi-audio) |
| Headphone jack (PWM-DAC), crypto engine | ✅ their drivers now probe too (they got no DMA channels before, see [What goes into the kernel](#what-goes-into-the-kernel)); the jack's sound card plays, but wasn't listened to |
| Display memory | ✅ the 512 MiB display-memory pool is reserved on every boot (before, a boot sometimes got only 32 MiB and the desktop came up at the wrong size) |
| HDMI kernel | ✅ unchanged: its device tree has no GPU, so X starts the normal way (the same path as the tested CPU-drawing switch) |
| Kernel build script | ✅ `PREPARE_ONLY=1` gives the same source tree and config as the tested kernel |
| Known problems | see [Known problems](#known-problems) |

## How it fits together

On the JH7110 the display controller and the GPU are two separate devices with two separate
drivers: `verisilicon` drives the HDMI output, `powervr` drives the GPU, which has no display of
its own. A program draws with Zink on the GPU, and Mesa's *kmsro* ("KMS render-only") code hands
the finished buffers to the display controller. The two devices show up as
`/dev/dri/by-path/platform-29400000.display-card` (display) and
`/dev/dri/by-path/platform-18000000.gpu-render` (GPU). Use those names in your own configs:
the `cardN` numbers are not guaranteed.

## What goes into the kernel

The HDMI kernel's source (Linux v7.4-rc7 plus the HDMI project's patches) plus 15 patches from
**[Opvolger/linux-drm-jh7110](https://github.com/Opvolger/linux-drm-jh7110)** at commit
`b8ffb01`. That repository has no license file, so the patches are **not copied** here: the build
downloads them and checks each one against [`patches.sha256`](patches.sha256).

| Patches | Author | What they do |
|---|---|---|
| 0025 | Samuel Holland | `ALTERNATIVE_3` macro for RISC-V errata code |
| 0026–0028 | Bo Gan | `ERRATA_SIFIVE_XPBMTUC`: simulates Svpbmt (uncached memory mappings) on the JH7110's SiFive U74 cores, which don't have it, by using the JH7110's uncached alias of RAM. The GPU doesn't see the CPU caches, so the memory they share has to be mapped uncached |
| 0029 | Dominique Belhachemi | the GPU in the JH7110 device tree |
| 0030–0034, 0036–0038 | Dominique Belhachemi | PowerVR driver changes: skip the "supported GPU" check, turn on the JH7110's extra GPU clocks and second reset line, log silent firmware resets, and fix fence release, the teardown of contexts and free lists, MMU flushes after a GPU loss, and a memory leak per submit |
| 0035 | Icenowy Zheng | power up the BXE-4-32's internal blocks (rascal and dust) through `RGX_CR_POWER_EVENT` |
| 0043 | Bas Magré | run the GPU at 594 MHz |

Then this project's own 4 patches, in [`patches/`](patches) and applied last:

| Patch | What it does |
|---|---|
| 0001 | `inno-hdmi` bridge driver: **I2S audio input**. It registers an HDMI audio codec through the DRM bridge connector (so the monitor's audio capabilities come from its EDID), programs the transmitter's audio registers (I2S, a 256 × fs master clock, the N/CTS clock regeneration values), sends the audio infoframe, and mutes the audio when no stream plays. The register sequence follows StarFive's vendor driver |
| 0002 | turns it on for the JH7110's HDMI controller |
| 0003 | VisionFive 2 device tree: a sound card, *StarFive-HDMI*, that links the I2S TX0 controller to the HDMI controller, with I2S TX0 providing the clocks. I2S TX0 runs from the board's 12.288 MHz audio master clock, which comes in on GPIO4 (as in StarFive's vendor device tree); mainline never routed that pin, so without it I2S TX0 has no clock and playback stops with an I/O error |
| 0004 | lets the 512 MiB display-memory (CMA) pool go anywhere in the first 2 GiB instead of exactly 0x70000000–0x8fffffff. With `RANDOMIZE_BASE` the kernel sometimes lands inside that window; the reservation then failed and the desktop got the 32 MiB default pool, too small for 2560×1440 |

The kernel config is the HDMI project's (Ubuntu's config plus its `config.sh`) plus
[`config-gpu.sh`](config-gpu.sh). In practice the only differences from the HDMI kernel's config
are `ERRATA_SIFIVE_XPBMTUC=y` (the PowerVR driver is already a module there), the version suffix
`-jh7110gpu`, and **`ASYNC_TX_DMA` off**: Ubuntu's initramfs loads the RAID modules, and with that
option they claim every DMA channel at boot, so the I2S and PWM-DAC sound drivers and the crypto
engine got none and never started. RAID parity is then computed by the CPU, as it already was (the
JH7110 has no DMA engine that can do it). At boot the kernel log shows `Using XPbmtUC bit 32`.

## What goes into Mesa

The **Mesa 26.3.0** release from archive.mesa3d.org (checksum from the Mesa release notes), plus 7
small patches from the same repository, also downloaded and checksum-checked:

| Patch | What it does |
|---|---|
| 0001 | lets the `verisilicon` display driver use the kmsro path |
| 0002–0004 | reuse render-target and scratch memory between renders instead of allocating it each time |
| 0005 | support the 8/16-bit "scaled" vertex formats in the GPU, instead of converting on the CPU |
| 0006 | start with a 64 MiB GPU free list |
| 0007 | `PVR_NO_ROBUST_BUFFER_ACCESS`, to skip bounds checks in shaders (faster) |

The build follows the same two stages as the upstream project: first Mesa's build-time compilers
(`mesa_clc`, the precompiler) with LLVM 18, then the drivers without LLVM. Mesa 26.3 needs a newer
meson than Ubuntu 24.04 has, so meson 1.12.1 (pinned, checksum-checked) goes into a private
Python virtualenv inside the build directory. The result is a Debian package, `mesa-jh7110-gpu`,
that installs only `/opt/jh7110-gpu` and the `/usr/local/bin/gpu-run` link.

## Requirements

- VisionFive 2 **v1.3B** with Ubuntu 24.04 and the HDMI kernel from
  [jh7110-hdmi-ubuntu-24.04](https://github.com/jtpsinc/jh7110-hdmi-ubuntu-24.04) (its build
  tools, and its source folder: the GPU kernel reuses its patches and `config.sh`)
- about 20 GB free disk space and **about 9 hours** of build time on the board
- the Mesa build packages, about 250 MB from Ubuntu: `sudo ./install-build-deps.sh` (also installs
  test tools: `vulkaninfo`, `vkcube`, `glxinfo`, `glxgears`, `kmscube`, `glmark2`)

## Build

```sh
git clone https://github.com/jtpsinc/jh7110-hdmi-ubuntu-24.04.git
git clone https://github.com/jtpsinc/jh7110-gpu-ubuntu-24.04.git
cd jh7110-gpu-ubuntu-24.04
sudo ./install-build-deps.sh
nohup ./build-mesa.sh   > mesa-build.log   2>&1 &   # about 2 hours
nohup ./build-kernel.sh > kernel-build.log 2>&1 &   # about 8 hours, can run at the same time
```

Both put their packages in `~/jh7110-gpu-build/`. `build-kernel.sh` expects the HDMI project
next to this one (set `HDMI=<folder>` otherwise). To check the patches and the config before the
long build, run it once with `PREPARE_ONLY=1`. The other settings are at the top of each script.

**Updating from an earlier version** (one without HDMI audio): `git pull`, then run
`build-kernel.sh` again and `sudo ./install.sh` as below. The script starts a fresh source branch
for the new patches in the same source folder, and the new package (version `-2jh7110gpu`)
replaces the old one. Mesa doesn't need rebuilding.

## Install, test, remove

```sh
sudo ./install.sh
sudo poweroff        # then unplug and replug the power
```

[`install.sh`](install.sh):

- downloads the firmware `rogue_36.50.54.182_v1.fw` from Imagination's linux-firmware repository
  (checksum-checked) into `/lib/firmware/powervr`, with its license in `/usr/share/doc/jh7110-gpu`
- installs the `mesa-jh7110-gpu` package
- puts the GPU kernel, initramfs and device tree in `/boot/gpu` and its modules in
  `/lib/modules/7.4.0-rc7-jh7110gpu`, and adds a GRUB entry *"Ubuntu, with Linux
  7.4.0-rc7-jh7110gpu (GPU kernel)"* (id `jh7110-gpu`)
- if LightDM is installed, adds the desktop switch described below
- tells GRUB to use the GPU kernel for the **next boot only**. If that boot fails, power-cycle again
  and you're back on the default kernel.

Then, on the GPU kernel:

```sh
gpu-run vulkaninfo --summary
gpu-run glxinfo -B          # in the desktop's terminal
gpu-run vkcube
```

- Boot the GPU kernel once more: `sudo grub-reboot jh7110-gpu`, then power-cycle
- Make it the default: `sudo grub-set-default jh7110-gpu` (with `GRUB_DEFAULT=saved`, as set up by
  the HDMI project); back with `sudo grub-set-default jh7110-hdmi`
- Remove everything: boot the HDMI kernel, then `sudo ./uninstall.sh`

## Using the GPU

`gpu-run <program>` sets these variables from `/opt/jh7110-gpu/env.sh` and starts the program:

| Variable | Why |
|---|---|
| `LD_LIBRARY_PATH`, `LIBGL_DRIVERS_PATH`, `GBM_BACKENDS_PATH`, `VK_DRIVER_FILES` | use the Mesa in `/opt/jh7110-gpu` instead of Ubuntu's |
| `PVR_I_WANT_A_BROKEN_VULKAN_DRIVER=1` | without it the PowerVR Vulkan driver refuses to load on this GPU |
| `PVR_NO_ROBUST_BUFFER_ACCESS=1` | faster shaders (no bounds check on every buffer read); a buggy program that reads past the end of a buffer can then get garbage or a GPU fault instead of zeros. Remove the line from `env.sh` if a program misbehaves |

You can also `. /opt/jh7110-gpu/env.sh` in a shell. Programs started without it use Ubuntu's Mesa
and draw on the CPU, as before.

To draw straight on the display without the desktop, stop it first (this logs you out):

```sh
sudo systemctl stop lightdm
sudo gpu-run kmscube -D /dev/dri/by-path/platform-29400000.display-card
sudo systemctl start lightdm
```

## The desktop

On the GPU kernel, LightDM starts X through `/usr/local/bin/jh7110-gpu-xserver`. When the GPU is
there, it starts X with the GPU Mesa and the settings in
`/etc/X11/jh7110-gpu.conf.d/20-jh7110-gpu-display.conf`: the `modesetting` driver on the display
device with **glamor** (X drawing through OpenGL on the GPU), and `AutoAddGPU false`, so X doesn't
also try to use the GPU as a second screen. The X log then shows `glamor X acceleration enabled on
zink Vulkan 1.2(PowerVR B-Series BXE-4-32 …)`. glamor also gives X the DRI3 extension, which
OpenGL and Vulkan programs need to show their pictures in a window.

On any other kernel, or if the GPU didn't come up, it starts X exactly as before.

To keep the desktop on the CPU even on the GPU kernel:

```sh
sudo mkdir -p /etc/jh7110-gpu && sudo touch /etc/jh7110-gpu/no-desktop-gpu
sudo systemctl restart lightdm      # logs you out
```

Delete that file to switch back. `gpu-run` keeps working either way.

## HDMI audio

On the GPU kernel the board has two sound cards: **StarFive-HDMI** (the monitor's speakers, or
its headphone jack) and **StarFive-PWMDAC-Sound-Card** (the board's own headphone jack). Check
with `aplay -l`, and play a spoken left/right test straight to HDMI with

```sh
speaker-test -D hw:StarFiveHDMI -c 2 -r 48000 -t wav -l 1
```

This works from a desktop session, or as a member of the `audio` group. Start with the monitor's
volume low: there is no hardware volume control, and this test plays at full level.

For the desktop's volume control and for sound from programs (a web browser, a video player) the
desktop needs a sound server. The
[desktop project](https://github.com/jtpsinc/jh7110-desktop-ubuntu-24.04) installs PipeWire,
names the two outputs *HDMI* and *Headphone jack*, and makes HDMI the default.

Limits:

- stereo only, at 48 or 32 kHz (16 or 32 bit). PipeWire converts other rates, such as 44.1 kHz,
  to 48 kHz.
- only the VisionFive 2 gets the HDMI sound card: other JH7110 boards may not bring the audio
  master clock in on GPIO4. Tested on a v1.3B.
- the HDMI kernel doesn't have it.

## Known problems

- **Killing a Vulkan program while it draws** (for example with `kill` or `timeout`) makes the GPU
  report a "Guilty lockup" and a page fault in the kernel log. The driver resets only that
  program's work; the desktop and other GPU programs carry on. Closing the window or pressing
  Ctrl-C doesn't do this.
- The X log shows `(EE) AIGLX error: verisilicon exports no extensions`. Mesa patch 0001 adds the
  `verisilicon` name to the driver list but not to the stub the X server loads for *indirect* GLX,
  so indirect GLX falls back to software. Normal (direct) OpenGL programs aren't affected;
  indirect GLX is mostly used by programs shown over `ssh -X`.
- Mesa prints `FINISHME: Core count fetching is unimplemented` and `powervr is not a conformant
  Vulkan implementation` for every Vulkan program. Both are expected.
- GNOME Web and other desktop programs keep using the CPU (Ubuntu's Mesa doesn't know this GPU).
  Starting them with `gpu-run` is untested.
- While sound plays, the kernel log shows `dw_axi_dmac_platform 16050000.dma-controller:
  apb_regs not initialized`. It is harmless: it shows for the board's headphone jack too, which
  plays normally.

## Notes

- Use a **power cycle** rather than `reboot` on the VisionFive 2: a warm reset after Linux has used
  the SD card often fails in the boot ROM.
- The firmware is closed-source and comes from Imagination, under its own license (redistribution
  allowed), which `install.sh` stores in `/usr/share/doc/jh7110-gpu`.
- More measurements (Half-Life 2, glmark2, a KDE session) and later experiments are in the
  upstream repository's README.

## Credits

- **Dominique Belhachemi**, **Bo Gan**, **Samuel Holland**, **Icenowy Zheng** and **Bas Magré** for
  the kernel patches, and
  **[Opvolger/linux-drm-jh7110](https://github.com/Opvolger/linux-drm-jh7110)** for collecting
  them, the Mesa patches and a working setup on Debian 13 that this project follows.
- **Imagination Technologies** and the Mesa developers for the open-source PowerVR kernel and Vulkan
  drivers, and the Zink developers for OpenGL on Vulkan.
- The HDMI kernel's credits apply here too, see
  [jh7110-hdmi-ubuntu-24.04](https://github.com/jtpsinc/jh7110-hdmi-ubuntu-24.04#credits).

## License

GPL-2.0, like the HDMI kernel project. The downloaded patches, Mesa and the firmware keep their own
authors and licenses.
