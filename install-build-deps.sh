#!/bin/bash
# Install the Ubuntu packages needed to build Mesa (and the GPU test tools).
# The kernel build needs the same packages as the HDMI kernel project (see its README).
#
#   sudo ./install-build-deps.sh
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Run this with sudo."; exit 1; }

BUILD="python3-venv python3-mako python3-yaml python3-packaging python3-ply python3-pycparser
 ninja-build pkgconf bison flex cmake glslang-tools
 llvm-18-dev libclang-18-dev libclang-cpp18-dev libclc-18-dev libclc-18 llvm-spirv-18
 libllvmspirvlib-18-dev spirv-tools libpolly-18-dev
 libdrm-dev libvulkan-dev libexpat1-dev zlib1g-dev libzstd-dev
 libx11-dev libxext-dev libxfixes-dev libxrandr-dev libxxf86vm-dev libx11-xcb-dev libxshmfence-dev
 libxcb1-dev libxcb-glx0-dev libxcb-shm0-dev libxcb-dri2-0-dev libxcb-dri3-dev libxcb-present-dev
 libxcb-sync-dev libxcb-xfixes0-dev libxcb-randr0-dev libxcb-keysyms1-dev"
# vulkaninfo/vkcube, glxinfo/eglinfo, kmscube and glmark2, for testing the GPU
TEST="vulkan-tools mesa-utils mesa-utils-bin kmscube glmark2-es2-drm glmark2-es2-x11 glmark2-x11"

apt-get update
# shellcheck disable=SC2086
apt-get install -y --no-install-recommends $BUILD $TEST
echo "BUILD DEPS INSTALLED"
