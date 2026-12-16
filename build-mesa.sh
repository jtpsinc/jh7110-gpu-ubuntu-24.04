#!/bin/bash
# Build Mesa with the PowerVR Vulkan driver and Zink (OpenGL on Vulkan) for the JH7110 GPU.
# Runs on the board itself, as a normal user (no sudo). Needs the packages from
# install-build-deps.sh.
# Output: $WORK/mesa-jh7110-gpu_<version>_riscv64.deb, which installs into /opt/jh7110-gpu only:
# Ubuntu's own Mesa is not touched.
#
# Settings (environment variables):
#   WORK   build directory   (default ~/jh7110-gpu-build)
#   JOBS   parallel jobs     (default: number of CPUs)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/sources.sh"
WORK=${WORK:-$HOME/jh7110-gpu-build}
JOBS=${JOBS:-$(nproc)}
PREFIX=/opt/jh7110-gpu
PKGVER=$MESA_VER-1jh7110gpu

missing=""
for t in curl patch ninja python3 llvm-config-18 glslangValidator pkg-config dpkg-deb; do command -v "$t" >/dev/null || missing="$missing $t"; done
python3 -c 'import mako, yaml, packaging, ply' 2>/dev/null || missing="$missing python3-mako/yaml/packaging/ply"
[ -z "$missing" ] || { echo "Missing build tools:$missing (run: sudo ./install-build-deps.sh)"; exit 1; }

mkdir -p "$WORK/mesa"
cd "$WORK/mesa"

echo "== downloading (each file is checked against its pinned checksum)"
download "$MESA_URL" "mesa-$MESA_VER.tar.xz" "$MESA_SHA256"
fetch_patches mesa/patches-26.3.0 patches
download "$MESON_URL" "$MESON_WHEEL" "$MESON_SHA256"

if [ ! -x venv/bin/meson ]; then
  echo "== meson $(echo "$MESON_WHEEL" | cut -d- -f2) in a private virtualenv"
  rm -rf venv
  python3 -m venv --system-site-packages venv
  venv/bin/pip install -q --no-index --no-deps "./$MESON_WHEEL"
fi
export PATH="$WORK/mesa/venv/bin:$PATH"

SRC=$WORK/mesa/mesa-$MESA_VER
if [ ! -f "$SRC/.patched" ]; then
  echo "== unpacking Mesa $MESA_VER and applying the patches"
  rm -rf "$SRC"
  tar xf "mesa-$MESA_VER.tar.xz"
  for p in patches/*.patch; do
    echo "   $(basename "$p")"
    patch -d "$SRC" -p1 --batch --forward --quiet < "$p"
  done
  touch "$SRC/.patched"
fi

# Stage 1: build tools the PowerVR driver needs at build time (OpenCL C compiler mesa_clc and
# the precompiled-shader compiler). These need LLVM/clang; the driver itself does not.
if [ ! -x stage1/install/bin/mesa_clc ]; then
  echo "== stage 1: build-time tools, started $(date)"
  rm -rf stage1
  meson setup stage1/obj "$SRC" --prefix="$WORK/mesa/stage1/install" \
    -Dbuildtype=release -Dplatforms= -Dgallium-drivers= -Dvulkan-drivers=imagination \
    -Dglx=disabled -Degl=disabled -Dgbm=disabled -Dopengl=false -Dgles1=disabled -Dgles2=disabled \
    -Dllvm=enabled -Dmesa-clc=enabled -Dinstall-mesa-clc=true \
    -Dprecomp-compiler=enabled -Dinstall-precomp-compiler=true \
    -Dvalgrind=disabled -Dlibunwind=disabled -Dlmsensors=disabled -Dvideo-codecs=
  nice -n 10 ninja -C stage1/obj -j "$JOBS" install
fi
export PATH="$WORK/mesa/stage1/install/bin:$PATH"

# Stage 2: the drivers. imagination = PowerVR Vulkan; zink = OpenGL/GLES on top of Vulkan;
# softpipe = software fallback. GLX/EGL/GBM for X11, not using glvnd, so programs only get
# this Mesa when they are started with gpu-run.
echo "== stage 2: drivers, started $(date)"
rm -rf stage2
meson setup stage2/obj "$SRC" --prefix=$PREFIX --libdir=lib \
  -Dbuildtype=release -Db_ndebug=true \
  -Dplatforms=x11 -Dvulkan-drivers=imagination -Dgallium-drivers=zink,softpipe \
  -Dglx=dri -Degl=enabled -Dgbm=enabled -Dglvnd=disabled -Dgles1=disabled -Dgles2=enabled \
  -Dllvm=disabled -Dmesa-clc=system -Dprecomp-compiler=system \
  -Dvalgrind=disabled -Dlibunwind=disabled -Dlmsensors=disabled -Dvideo-codecs=
nice -n 10 ninja -C stage2/obj -j "$JOBS"

echo "== packaging"
P=$WORK/mesa/stage2/pkg
DESTDIR=$P ninja -C stage2/obj install >/dev/null
rm -rf "$P$PREFIX/include" "$P$PREFIX/lib/pkgconfig"
install -D -m644 "$HERE/files/env.sh" "$P$PREFIX/env.sh"
install -D -m755 "$HERE/files/gpu-run" "$P$PREFIX/bin/gpu-run"
mkdir -p "$P/usr/local/bin"
ln -s $PREFIX/bin/gpu-run "$P/usr/local/bin/gpu-run"

# Depends: the Ubuntu packages that provide the libraries these files link against
deps=$(find "$P$PREFIX/lib" -name '*.so*' -type f -exec objdump -p {} + 2>/dev/null |
  awk '/NEEDED/ {print $2}' | sort -u | while read -r lib; do
    [ -e "$P$PREFIX/lib/$lib" ] && continue
    path=$(ldconfig -p | awk -v l="$lib" '$1 == l && /riscv/ {print $NF; exit}')
    [ -n "$path" ] && dpkg -S "$(readlink -f "$path")" 2>/dev/null | cut -d: -f1
  done | sort -u | paste -sd, | sed 's/,/, /g')

mkdir -p "$P/DEBIAN"
cat > "$P/DEBIAN/control" <<EOF
Package: mesa-jh7110-gpu
Version: $PKGVER
Architecture: riscv64
Maintainer: jh7110-gpu-ubuntu <noreply@localhost>
Section: libs
Priority: optional
Depends: $deps
Description: Mesa $MESA_VER for the StarFive JH7110 GPU (PowerVR BXE-4-32), in $PREFIX
 PowerVR Vulkan driver and Zink (OpenGL and OpenGL ES on Vulkan), installed in $PREFIX
 only; Ubuntu's Mesa is not replaced. Run a program on the GPU with: gpu-run <program>
EOF
dpkg-deb --root-owner-group --build -Zxz "$P" "$WORK/mesa-jh7110-gpu_${PKGVER}_riscv64.deb" >/dev/null
echo "== finished $(date)"
ls -la "$WORK/mesa-jh7110-gpu_${PKGVER}_riscv64.deb"
echo "Depends: $deps"
