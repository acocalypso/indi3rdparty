#!/usr/bin/env bash

set -euo pipefail

if (( $# != 1 )); then
  echo "Usage: $0 INDI_3RDPARTY_SOURCE" >&2
  exit 2
fi

source_root="$(readlink -f "$1")"
debian_root="$source_root/debian"

[[ -d "$debian_root" ]] || {
  echo "Upstream Debian metadata directory not found: $debian_root" >&2
  exit 1
}

# libfli2 and libflipro2 both install 99-fli.rules upstream. Keep the shared
# rule in libfli2 and make the Pro runtime depend on it so the packages remain
# independently functional and can be installed together.
if [[ -f "$debian_root/libfli/libflipro2.install" && -f "$debian_root/libfli/control" ]]; then
  sed -i '\|usr/lib/udev/rules.d/|d' "$debian_root/libfli/libflipro2.install"
  sed -i '/^Package: libflipro2$/,/^Description:/ s/^Depends: ${shlibs:Depends}/Depends: libfli2 (= ${binary:Version}), ${shlibs:Depends}/' \
    "$debian_root/libfli/control"
fi

# These hand-written dependencies use package names removed or renamed in
# Trixie. dpkg-shlibdeps supplies the current libftdi1-2 relationship.
for control in \
  "$debian_root/libqsi/control" \
  "$debian_root/indi-nightscape/control"; do
  if [[ -f "$control" ]]; then
    sed -i 's/, libftdi1\([[:space:]]*$\)/\1/' "$control"
  fi
done

# Trixie exposes the linked client library as libpigpiod-if2-1t64; the old
# explicit dependencies include unavailable package names. The generated
# shlibs dependency supplies the correct current runtime package.
for control in \
  "$debian_root/indi-asi-power/control" \
  "$debian_root/indi-rpi-gpio/control"; do
  if [[ -f "$control" ]]; then
    sed -i 's/, libpigpiod-if2-1, libpigpiod\([[:space:]]*$\)/\1/' "$control"
  fi
done

# The legacy debug package points to the similarly named indi-avalon package
# instead of the runtime produced from its own source package.
if [[ -f "$debian_root/indi-avalonud/control" ]]; then
  sed -i '/^Package: indi-avalonud-dbg$/,/^Description:/ s/^Depends: indi-avalon (/Depends: indi-avalonud (/' \
    "$debian_root/indi-avalonud/control"
fi

# Upstream ships some rules files without execute permission, but make_deb_pkgs
# invokes them directly through fakeroot.
find "$debian_root" -type f -name rules -exec chmod +x {} +

# Firmware now installs below /usr on merged-/usr Debian systems.
if [[ -f "$debian_root/libfishcamp/libfishcamp.install" ]]; then
  sed -i 's|^lib/firmware/|usr/lib/firmware/|' "$debian_root/libfishcamp/libfishcamp.install"
fi

# indi-libcamera probes for properties::PixelArrayArea with
# check_cxx_source_compiles, which also links the probe but without
# libcamera, so the check always fails and the driver falls back to
# PixelArraySize, which Raspberry Pi OS's libcamera no longer has. The probe
# only needs to compile.
libcamera_cmake="$source_root/indi-libcamera/CMakeLists.txt"
if [[ -f "$libcamera_cmake" ]] && ! grep -q 'CMAKE_TRY_COMPILE_TARGET_TYPE' "$libcamera_cmake"; then
  grep -q '^set(CMAKE_REQUIRED_FLAGS "-std=c++20")$' "$libcamera_cmake" || {
    echo "indi-libcamera PixelArrayArea probe changed upstream: $libcamera_cmake" >&2
    exit 1
  }
  sed -i \
    -e 's/^set(CMAKE_REQUIRED_FLAGS "-std=c++20")$/&\nset(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)/' \
    -e 's/^unset(CMAKE_REQUIRED_FLAGS)$/&\nunset(CMAKE_TRY_COMPILE_TARGET_TYPE)/' \
    "$libcamera_cmake"
fi

echo "Applied Debian Trixie metadata compatibility fixes."
