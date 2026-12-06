#!/usr/bin/bash
set -euo pipefail
umask 077
if [[ ! -f /.dockerenv ]] || ! awk '$5 == "/source" && $6 ~ /(^|,)ro(,|$)/ { found=1 } END { exit !found }' /proc/self/mountinfo; then
  printf 'Refusing package install: Docker with a read-only /source mount is required.\n' >&2
  exit 2
fi
if ! awk '$5 == "/output" && $6 ~ /(^|,)rw(,|$)/ { found=1 } END { exit !found }' /proc/self/mountinfo; then
  printf 'An isolated writable /output bind mount is required.\n' >&2; exit 2
fi
if [[ -n $(find /output -mindepth 1 -maxdepth 1 -print -quit) ]]; then
  printf 'Output directory must be a new empty directory.\n' >&2; exit 2
fi
if [[ ! ${OUTPUT_UID:-} =~ ^[0-9]+$ || ! ${OUTPUT_GID:-} =~ ^[0-9]+$ ]]; then
  printf 'Output owner IDs are required.\n' >&2; exit 2
fi
source /source/packaging/release-profile.sh
select_release_profile
finish_build() {
  local archive
  if [[ -d /package-cache ]]; then
    mkdir -p /output/package-cache
    for archive in /var/cache/pacman/pkg/*.pkg.tar.zst /var/cache/pacman/pkg/*.pkg.tar.zst.sig; do
      if [[ -f $archive && ! -L $archive ]]; then cp -- "$archive" /output/package-cache/; fi
    done
  fi
  chown -R "$OUTPUT_UID:$OUTPUT_GID" /output
}
trap finish_build EXIT
# Cache only downloaded inputs. Pacman still verifies repository checksums and
# package signatures on every install; compiler output caches stay independent.
if [[ -d /package-cache ]]; then
  for archive in /package-cache/*.pkg.tar.zst /package-cache/*.pkg.tar.zst.sig; do
    if [[ -f $archive && ! -L $archive ]]; then cp -- "$archive" /var/cache/pacman/pkg/; fi
  done
fi
source /source/packaging/release-phases.sh
export PHASE_TIMINGS
# At most two compiler jobs; do not turn host CPU count into unbounded RAM use.
export WEATHER_BUILD_JOBS=${WEATHER_BUILD_JOBS:-2}
[[ $WEATHER_BUILD_JOBS =~ ^[12]$ ]] || { printf 'Build jobs must be 1 or 2.\n' >&2; exit 2; }
# Configuration below belongs exclusively to this disposable container.
printf 'Server = https://archive.archlinux.org/repos/2026/12/04/$repo/os/$arch\n' > /etc/pacman.d/mirrorlist
dependency_packages=(base-devel git jq hyprland qt6-base qt6-declarative qt6-shadertools gtk4 gtk4-layer-shell json-glib libepoxy libnotify strace python curl noto-fonts)
if [[ $release_validation_mode == full ]]; then
  dependency_packages+=(quickshell qt6-tools qt6-wayland clang noto-fonts-cjk)
fi
install_dependencies() {
  local attempt
  # Archive downloads can stall briefly. Retry the verified transaction using
  # pacman's retained download cache. Replace its short per-transfer timeout
  # with the explicit overall deadline, so slow archive connections can finish.
  for attempt in 1 2 3; do
    if timeout --kill-after=10s 600 pacman -Syyuu --noconfirm --needed --disable-download-timeout "${dependency_packages[@]}"; then
      return 0
    fi
    if (( attempt < 3 )); then
      printf 'Dependency download/transaction failed; retrying (%s/3).\n' "$attempt" >&2
      sleep "$((attempt * 5))"
    fi
  done
  return 1
}
run_phase dependency-setup install_dependencies
# Omarchy 4.6 ships patched native packages. Arch's same-version compositor
# does not contain those patches; install the exact Omarchy build after the
# frozen Arch base. Checksums anchor downloads and signatures authenticate them.
download_omarchy_package() {
  local filename=$1 checksum=$2
  local package="/var/cache/pacman/pkg/$filename" stage
  if ! printf '%s  %s\n' "$checksum" "$package" | sha256sum --check --status 2>/dev/null; then
    stage=$(mktemp /tmp/weather-omarchy-package.XXXXXXXX)
    curl -q --proto '=https' --proto-redir '=https' --tlsv1.2 --fail --location \
      --max-time 180 --max-filesize 134217728 --silent --show-error \
      "https://pkgs.omarchy.org/stable/x86_64/$filename" -o "$stage"
    printf '%s  %s\n' "$checksum" "$stage" | sha256sum --check --strict
    mv -- "$stage" "$package"
  fi
  printf '%s  %s\n' "$checksum" "$package" | sha256sum --check --strict
  curl -q --proto '=https' --proto-redir '=https' --tlsv1.2 --fail --location \
    --max-time 60 --max-filesize 65536 --silent --show-error \
    "https://pkgs.omarchy.org/stable/x86_64/$filename.sig" -o "$package.sig"
}
omarchy_keyring=omarchy-keyring-20261203-1-any.pkg.tar.zst
omarchy_aquamarine=aquamarine-0.16.0-1.3-x86_64.pkg.tar.zst
omarchy_hyprland=hyprland-0.57.2-12-x86_64.pkg.tar.zst
run_phase omarchy-keyring-download download_omarchy_package "$omarchy_keyring" ff593d83b09465e7424e7d1f7be8a4892e9ddd677d95ffb849d2f4c9a896ad95
# Bootstrap only public keyring files from this checksum-pinned trust anchor.
# All packages, including the keyring itself, are signature-checked below.
omarchy_keyring_root=$(mktemp -d /tmp/weather-omarchy-keyring.XXXXXXXX)
tar --extract --file "/var/cache/pacman/pkg/$omarchy_keyring" --directory "$omarchy_keyring_root" usr/share/pacman/keyrings
# The base image can verify Arch packages using public keys without carrying a
# local secret key. Generate the container's signing key before populate signs
# Omarchy's trusted keys; never import a host's private signing material.
run_phase omarchy-keyring-init pacman-key --init
run_phase omarchy-keyring-trust pacman-key --populate-from "$omarchy_keyring_root/usr/share/pacman/keyrings" --populate omarchy
run_phase omarchy-aquamarine-download download_omarchy_package "$omarchy_aquamarine" 959fab7e6a2ce3ef216349c36a981de87855bcf1cd679631339e2e3ae7f4aa8f
run_phase omarchy-hyprland-download download_omarchy_package "$omarchy_hyprland" aa76e0245a032cf3b43da0115ef43d81568c394c9169f8d7ba2ac8e78ecf11c3
omarchy_native_packages=("$omarchy_keyring" "$omarchy_aquamarine" "$omarchy_hyprland")
if [[ $release_validation_mode == full ]]; then
  omarchy_quickshell=quickshell-0.3.2.r7.g2b4501a-15-x86_64.pkg.tar.zst
  run_phase omarchy-quickshell-download download_omarchy_package "$omarchy_quickshell" 4230a700b2cf968a62f3082443b8164d2c23bde8827644740a1016e54dc2f844
  omarchy_native_packages+=("$omarchy_quickshell")
fi
omarchy_native_paths=()
for filename in "${omarchy_native_packages[@]}"; do
  package="/var/cache/pacman/pkg/$filename"
  run_phase "signature-$filename" pacman-key --verify "$package.sig" "$package"
  omarchy_native_paths+=("$package")
done
run_phase omarchy-native-install pacman -U --noconfirm "${omarchy_native_paths[@]}"
[[ $(pacman -Q hyprland) == 'hyprland 0.57.2-12' ]]
[[ $(pacman -Q aquamarine) == 'aquamarine 0.16.0-1.3' ]]
[[ $(pacman -Q qt6-base) == 'qt6-base 6.12.1-1' ]]
[[ $(pacman -Q qt6-declarative) == 'qt6-declarative 6.12.1-1' ]]
if [[ $release_validation_mode == full ]]; then
  [[ $(pacman -Q quickshell) == 'quickshell 0.3.2.r7.g2b4501a-15' ]]
fi
# Keep the native snapshot while advancing the security-patched compiler. Both
# the archive checksum and Arch signature are required; installation stays in
# this disposable container, and pacman records the actual compiler version.
compiler_start=$(date +%s%N)
compiler_package=/var/cache/pacman/pkg/go-2:1.27.4-1-x86_64.pkg.tar.zst
if ! printf '80efa5d5375cdfc3ed5748fc1d9ba074190233c8250c08d58e206ca3869c60ed  %s\n' "$compiler_package" | sha256sum --check --status 2>/dev/null; then
  compiler_download=$(mktemp /tmp/weather-go-compiler.XXXXXXXX.pkg.tar.zst)
  curl -q --proto '=https' --proto-redir '=https' --tlsv1.2 --fail --location \
    --max-time 120 --max-filesize 67108864 --silent --show-error \
    https://archive.archlinux.org/repos/2026/11/22/extra/os/x86_64/go-2%3A1.27.4-1-x86_64.pkg.tar.zst \
    -o "$compiler_download"
  mv -- "$compiler_download" "$compiler_package"
fi
printf '80efa5d5375cdfc3ed5748fc1d9ba074190233c8250c08d58e206ca3869c60ed  %s\n' \
  "$compiler_package" | sha256sum --check --strict
curl --proto '=https' --proto-redir '=https' --tlsv1.2 --fail --location \
  --max-time 60 --max-filesize 65536 --silent --show-error \
  https://archive.archlinux.org/repos/2026/11/22/extra/os/x86_64/go-2%3A1.27.4-1-x86_64.pkg.tar.zst.sig \
  -o "$compiler_package.sig"
run_phase compiler-signature pacman-key --verify "$compiler_package.sig" "$compiler_package"
run_phase compiler-security-update pacman -U --noconfirm "$compiler_package"
[[ $(pacman -Q go) == 'go 2:1.27.4-1' ]]
[[ $(go env GOVERSION) == 'go1.27.4-X:nodwarf5' ]]
printf 'compiler-pin\t%s\t0\n' "$((($(date +%s%N)-compiler_start)/1000000))" >> "$PHASE_TIMINGS"
# Full audits analyze and exercise the widget against real, pinned Omarchy
# modules. Routine releases rely on the already-completed local widget tests.
if [[ $release_validation_mode == full ]]; then
  omarchy_start=$(date +%s%N)
  omarchy_imports=$(mktemp -d /tmp/weather-omarchy-imports.XXXXXXXX)
  curl --proto '=https' --proto-redir '=https' --tlsv1.2 --fail --location --silent --show-error \
    --max-time 180 --max-filesize 134217728 \
    https://pkgs.omarchy.org/stable/x86_64/omarchy-4.6.0-1-x86_64.pkg.tar.zst \
    -o "$omarchy_imports/omarchy.pkg.tar.zst"
  printf '1ff1aff29d8b2ea33c1267c6998f3192f44cddb3a04924469c4964942bae5091  %s\n' \
    "$omarchy_imports/omarchy.pkg.tar.zst" | sha256sum --check --strict
  tar --extract --file "$omarchy_imports/omarchy.pkg.tar.zst" --directory "$omarchy_imports" \
    usr/share/omarchy/shell
  printf 'omarchy-modules\t%s\t0\n' "$((($(date +%s%N)-omarchy_start)/1000000))" >> "$PHASE_TIMINGS"
  export OMARCHY_SHELL_ROOT="$omarchy_imports/usr/share/omarchy/shell"
  export WEATHER_REQUIRE_BAR_TEST=1
fi
export XDG_RUNTIME_DIR
XDG_RUNTIME_DIR=$(mktemp -d /tmp/weather-qt-runtime.XXXXXXXX)
run_phase release-total bash /source/packaging/build-go-release.sh
