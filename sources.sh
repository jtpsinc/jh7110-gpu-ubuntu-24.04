# Where everything this project downloads comes from, pinned. Sourced by the other scripts.

# The GPU kernel patches and the Mesa patches: from github.com/Opvolger/linux-drm-jh7110 at this
# commit. Each file is checked against patches.sha256 before it is used.
OPVOLGER_URL=https://raw.githubusercontent.com/Opvolger/linux-drm-jh7110
OPVOLGER_COMMIT=b8ffb0103274b9c2c95db45fdd2d4cf1530035ed

# Mesa release (checksum from the Mesa 26.3.0 release notes)
MESA_VER=26.3.0
MESA_URL=https://archive.mesa3d.org/mesa-$MESA_VER.tar.xz
MESA_SHA256=91d729aa68bb89e4ec857841300bbe922bcb3e52b1f97566ca83930d3b28343a

# Mesa 26.3 needs meson 1.5 or newer; Ubuntu 24.04 has 1.3. This wheel from PyPI goes into a
# private virtualenv inside the build directory.
MESON_WHEEL=meson-1.12.1-py3-none-any.whl
MESON_URL=https://files.pythonhosted.org/packages/py3/m/meson/$MESON_WHEEL
MESON_SHA256=930bc7542cbd9f57009e182fd014eba48cf1a0180a7b9006d2d32d8f168d8b02

# PowerVR GPU firmware (a closed binary from Imagination; see LICENSE.powervr in that repository)
FW_NAME=rogue_36.50.54.182_v1.fw
FW_BASE=https://gitlab.freedesktop.org/imagination/linux-firmware/-/raw/8a58f81883f7be458daa34e418cc4079f995b279
FW_SHA256=59127d3a02e48876310a520b7dc355f7430d3748d2940caaa33f39237d517abb

# download <url> <file> <sha256>: download unless already there, then check the checksum
download() {
  if [ ! -f "$2" ]; then
    curl -fsSL --retry 3 -o "$2.part" "$1" || { echo "download failed: $1"; rm -f "$2.part"; exit 1; }
    mv "$2.part" "$2"
  fi
  echo "$3  $2" | sha256sum -c --quiet - || { echo "checksum mismatch: $2 (from $1)"; rm -f "$2"; exit 1; }
}

# fetch_patches <dir in the Opvolger repository> <destination dir>
fetch_patches() {
  local sum path
  mkdir -p "$2"
  while read -r sum path; do
    case "$path" in "$1"/*) download "$OPVOLGER_URL/$OPVOLGER_COMMIT/$path" "$2/$(basename "$path")" "$sum" ;; esac
  done < "$HERE/patches.sha256"
}
