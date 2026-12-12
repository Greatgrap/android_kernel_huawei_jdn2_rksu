#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KERNEL_DIR="${SCRIPT_DIR}/kernel"
OUT_DIR="${SCRIPT_DIR}/out"
RELEASE_DIR="${SCRIPT_DIR}/release"
TOOLCHAIN_DIR="${TOOLCHAIN_DIR:-${SCRIPT_DIR}/toolchain/aarch64-linux-android-4.9}"
PYTHON2_BIN="${PYTHON2_BIN:-${SCRIPT_DIR}/toolchain/bin}"

export ARCH=arm64
export SUBARCH=arm64
export CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-android-}"
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-HarmonyOS}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-localhost}"
export KBUILD_BUILD_VERSION="${KBUILD_BUILD_VERSION:-1}"

if [ -d "${TOOLCHAIN_DIR}/bin" ]; then
    export PATH="${TOOLCHAIN_DIR}/bin:${PATH}"
fi
if [ -d "${PYTHON2_BIN}" ]; then
    export PATH="${PYTHON2_BIN}:${PATH}"
fi

if ! command -v "${CROSS_COMPILE}gcc" >/dev/null 2>&1; then
    echo "[ERROR] Cross compiler '${CROSS_COMPILE}gcc' not found in PATH."
    echo "        Please place Android 9 aarch64-linux-android-4.9 in: ${TOOLCHAIN_DIR}"
    exit 1
fi

JOBS="${JOBS:-$(nproc)}"
CMDLINE_BASE="loglevel=4 initcall_debug=n page_tracker=on unmovable_isolate1=2:192M,3:224M,4:256M printktimer=0xfff0a000,0x534,0x538"

echo "==> Building JDN2-W09HN (Kirin 710, Linux 4.9.148) with RKSU (${JOBS} jobs)..."
mkdir -p "${OUT_DIR}" "${RELEASE_DIR}"

make -C "${KERNEL_DIR}" ARCH=arm64 O="${OUT_DIR}" merge_kirin710_defconfig
make -C "${KERNEL_DIR}" ARCH=arm64 O="${OUT_DIR}" -j"${JOBS}"

IMAGE_GZ="${OUT_DIR}/arch/arm64/boot/Image.gz"
if [ ! -f "${IMAGE_GZ}" ]; then
    echo "[ERROR] Build finished but ${IMAGE_GZ} was not generated."
    exit 1
fi

echo "==> Packing bootable kernel images..."
pushd "${KERNEL_DIR}/tools" >/dev/null

./mkbootimg \
    --kernel "${IMAGE_GZ}" \
    --base 0x0 \
    --cmdline "${CMDLINE_BASE} androidboot.selinux=enforcing buildvariant=user" \
    --tags_offset 0x07A00000 \
    --kernel_offset 0x00080000 \
    --ramdisk_offset 0x07c00000 \
    --header_version 1 \
    --os_version 9 \
    --os_patch_level 2020-10-01 \
    --output "${RELEASE_DIR}/JDN2_HarmonyOS2.0_RKSU.img"

./mkbootimg \
    --kernel "${IMAGE_GZ}" \
    --base 0x0 \
    --cmdline "${CMDLINE_BASE} androidboot.selinux=permissive buildvariant=user" \
    --tags_offset 0x07A00000 \
    --kernel_offset 0x00080000 \
    --ramdisk_offset 0x07c00000 \
    --header_version 1 \
    --os_version 9 \
    --os_patch_level 2020-10-01 \
    --output "${RELEASE_DIR}/JDN2_HarmonyOS2.0_RKSU_PM.img"

popd >/dev/null

echo "==> Done! Output images:"
ls -lh "${RELEASE_DIR}/JDN2_HarmonyOS2.0_RKSU.img" "${RELEASE_DIR}/JDN2_HarmonyOS2.0_RKSU_PM.img"
