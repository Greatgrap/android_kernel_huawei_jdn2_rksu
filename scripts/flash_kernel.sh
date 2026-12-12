#!/system/bin/sh
# 仅替换 kernel 分区脚本（不清理 /data/adb，不卸载管理器，供 MT 管理器以 Root 权限执行）
# 自动查找同目录下的 JDN2_HarmonyOS2.0_RKSU.img 或 RKSU_kernel.img（也支持传入镜像路径参数）

set -u

if [ "$(id -u)" -ne 0 ]; then
    echo "[错误] 请在 MT 管理器中勾选 Root 权限运行此脚本！"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd)"
IMG_PATH=""

if [ $# -ge 1 ] && [ -f "$1" ]; then
    IMG_PATH="$1"
else
    for name in JDN2_HarmonyOS2.0_RKSU.img RKSU_kernel.img; do
        if [ -f "${SCRIPT_DIR}/${name}" ]; then
            IMG_PATH="${SCRIPT_DIR}/${name}"
            break
        fi
    done
fi

if [ -z "${IMG_PATH}" ] || [ ! -f "${IMG_PATH}" ]; then
    echo "[错误] 未在脚本同目录下找到 JDN2_HarmonyOS2.0_RKSU.img 或 RKSU_kernel.img！"
    echo "       当前目录: ${SCRIPT_DIR}"
    exit 1
fi

# 校验 Android bootimg 魔数 ("ANDROID!")
MAGIC="$(dd if="${IMG_PATH}" bs=8 count=1 2>/dev/null)"
if [ "${MAGIC}" != "ANDROID!" ]; then
    echo "[错误] $(basename "${IMG_PATH}") 不是有效的 Android boot/kernel 镜像（魔数校验失败）！"
    exit 1
fi

# 自动定位华为 kernel 分区块设备
KERNEL_DEV=""
for p in \
    /dev/block/by-name/kernel \
    /dev/block/bootdevice/by-name/kernel \
    /dev/block/platform/hi_mci.0/by-name/kernel
do
    if [ -e "${p}" ]; then
        KERNEL_DEV="${p}"
        break
    fi
done

if [ -z "${KERNEL_DEV}" ]; then
    KERNEL_DEV="$(find /dev/block -name kernel 2>/dev/null | head -n 1)"
fi

if [ -z "${KERNEL_DEV}" ] || [ ! -e "${KERNEL_DEV}" ]; then
    echo "[错误] 未能自动找到 kernel 分区设备，已中止操作！"
    exit 1
fi

# 校验镜像体积不超过分区大小
IMG_SIZE="$(wc -c < "${IMG_PATH}" 2>/dev/null)"
PART_SIZE="$(blockdev --getsize64 "${KERNEL_DEV}" 2>/dev/null || echo 0)"
if [ "${PART_SIZE}" -gt 0 ] && [ "${IMG_SIZE}" -gt "${PART_SIZE}" ]; then
    echo "[错误] 镜像大小 (${IMG_SIZE} 字节) 大于分区大小 (${PART_SIZE} 字节)，已中止！"
    exit 1
fi

echo "========================================="
echo "  仅替换 kernel 分区脚本"
echo "========================================="
echo "镜像路径: ${IMG_PATH} (${IMG_SIZE} 字节)"
echo "目标分区: ${KERNEL_DEV} (${PART_SIZE} 字节)"
echo ""
echo "正在写入 kernel 分区..."

if dd if="${IMG_PATH}" of="${KERNEL_DEV}" bs=4096 conv=fsync; then
    sync
    echo ""
    echo "========================================="
    echo "刷入成功！未改动 /data/adb 与管理器。"
    echo "请手动重启平板使新内核生效。"
    echo "========================================="
else
    echo "[错误] 写入 kernel 分区失败！请检查日志后再决定是否重启。"
    exit 1
fi
