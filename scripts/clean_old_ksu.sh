#!/system/bin/sh
# 彻底清空 /data/adb 下所有 Root 配置，并刷入同目录下的 RKSU_kernel.img（供 MT 管理器以 Root 权限执行）
# 为防变砖，刷入前仍会将当前原厂 kernel 分区备份到 /sdcard/stock_kernel_*.img

set -u

if [ "$(id -u)" -ne 0 ]; then
    echo "[错误] 请在 MT 管理器中勾选 Root 权限运行此脚本！"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd)"
IMG_NAME="RKSU_kernel.img"
IMG_PATH="${SCRIPT_DIR}/${IMG_NAME}"

if [ ! -f "${IMG_PATH}" ]; then
    echo "[错误] 未在脚本同目录下找到 ${IMG_NAME}！"
    echo "       请将 ${IMG_NAME} 与本脚本放在同一文件夹后再运行。"
    echo "       当前目录: ${SCRIPT_DIR}"
    exit 1
fi

# 校验 Android bootimg 魔数 ("ANDROID!")
MAGIC="$(dd if="${IMG_PATH}" bs=8 count=1 2>/dev/null)"
if [ "${MAGIC}" != "ANDROID!" ]; then
    echo "[错误] ${IMG_NAME} 不是有效的 Android boot/kernel 镜像（魔数校验失败）！"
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
    echo "[错误] 未能自动找到 kernel 分区设备，已中止操作，未做任何修改！"
    exit 1
fi

# 校验镜像体积不超过分区大小
IMG_SIZE="$(wc -c < "${IMG_PATH}" 2>/dev/null)"
PART_SIZE="$(blockdev --getsize64 "${KERNEL_DEV}" 2>/dev/null || echo 0)"
if [ "${PART_SIZE}" -gt 0 ] && [ "${IMG_SIZE}" -gt "${PART_SIZE}" ]; then
    echo "[错误] 镜像大小 (${IMG_SIZE} 字节) 大于分区大小 (${PART_SIZE} 字节)，已中止！"
    exit 1
fi

TS="$(date +%Y%m%d_%H%M%S)"
STOCK_BACKUP="/sdcard/stock_kernel_${TS}.img"

echo "========================================="
echo "  彻底清理 Root 配置 + 刷入 RKSU 内核脚本"
echo "========================================="
echo "镜像路径: ${IMG_PATH} (${IMG_SIZE} 字节)"
echo "目标分区: ${KERNEL_DEV} (${PART_SIZE} 字节)"
echo ""

echo "[1/4] 备份原厂 kernel 分区到 ${STOCK_BACKUP} ..."
if ! dd if="${KERNEL_DEV}" of="${STOCK_BACKUP}" bs=4096 2>/dev/null; then
    echo "[错误] 备份原厂 kernel 分区失败，已中止刷入！"
    exit 1
fi

echo "[2/4] 彻底清空 /data/adb 下所有 Root 配置与模块..."
if [ -d "/data/adb" ]; then
    rm -rf /data/adb/* /data/adb/.[!.]* /data/adb/..?* 2>/dev/null || true
    echo "  -> /data/adb 已清空"
fi

echo "[3/4] 卸载旧版 KernelSU 管理器..."
for pkg in me.weishu.kernelsu com.rifsxd.ksunext com.sukisu.ultra; do
    if pm path "${pkg}" >/dev/null 2>&1; then
        pm uninstall "${pkg}" && echo "  -> 已卸载 ${pkg}" || echo "  -> 卸载 ${pkg} 失败，请手动卸载"
    fi
done

echo "[4/4] 正在刷入 ${IMG_NAME} 到 ${KERNEL_DEV} ..."
if dd if="${IMG_PATH}" of="${KERNEL_DEV}" bs=4096 conv=fsync; then
    sync
    echo "  -> 刷入成功！"
else
    echo "[严重错误] 刷入失败！原厂内核备份位于: ${STOCK_BACKUP}"
    echo "           请勿重启，先恢复备份：dd if=${STOCK_BACKUP} of=${KERNEL_DEV} bs=4096 conv=fsync"
    exit 1
fi

echo "========================================="
echo "全部完成！/data/adb 剩余内容："
ls -la /data/adb 2>/dev/null || true
echo ""
echo "原厂内核安全备份: ${STOCK_BACKUP}"
echo "请手动重启平板，开机后安装最新版官方 KernelSU Manager。"
echo "========================================="
