#!/usr/bin/env bash
set -euo pipefail

if (( $# != 1 )); then
  echo "Usage: $0 INDI_3RDPARTY_SOURCE" >&2
  exit 2
fi
source_root="$(readlink -f "$1")"
[[ -d "$source_root/debian" ]] || exit 1

# Pin external SDK sources so a rebuild does not silently change its ABI.
fetch_source() {
  local repository="$1" revision="$2" target="$3"
  git init "$source_root/$target"
  git -C "$source_root/$target" remote add origin "$repository"
  git -C "$source_root/$target" fetch --depth 1 origin "$revision"
  git -C "$source_root/$target" checkout --detach FETCH_HEAD
}

fetch_source https://github.com/ahp-electronics/libahp-xc.git \
  8561046e7bfac572b24e29d106aeeb39ff933e4b libahp-xc
# Use the INDI packaging rules, which expect a nested source directory.
cp "$source_root/libahp-xc/debian/changelog" "$source_root/debian/libahp-xc/changelog"
cp "$source_root/libahp-xc/LICENSE.md" "$source_root/debian/libahp-xc/copyright"

fetch_source https://github.com/knro/libbno08x.git \
  2f8d6fc70a7f3fb224a46675c7bb9aecae046459 libbno08x
cp -a "$source_root/libbno08x/debian" "$source_root/debian/libbno08x"
cp "$source_root/libbno08x/license.txt" "$source_root/debian/libbno08x/copyright"
# make_deb_pkgs overlays the INDI CMake modules onto each copied source tree.
# Keep BNO08x's version-aware discovery so Trixie's libgpiod v2 API is selected.
cp "$source_root/libbno08x/cmake_modules/FindGPIOD.cmake" "$source_root/cmake_modules/FindGPIOD.cmake"
sed -i 's/dh $@$/dh $@ --buildsystem=cmake --sourcedirectory=libbno08x/' \
  "$source_root/debian/libbno08x/rules"
# Include the pkg-config metadata installed outside the library directory.
echo 'usr/share/pkgconfig/' >> "$source_root/debian/libbno08x/libbno08x-dev.install"

# indi-libcamera builds against Raspberry Pi OS's own librpicam-app-dev and
# libcamera-dev (see build-arm64.yml). Do not package rpicam-apps here: its
# files belong to rpicam-apps-core and librpicam-app1 on Raspberry Pi OS.
find "$source_root/debian" -type f -name rules -exec chmod +x {} +
