# JDN2-W09HN HarmonyOS 2.0 Kernel (RKSU)

基于华为官方开源内核（`JDN2-W09HN_02_HarmonyOS_opensource`，Linux **4.9.148**，麒麟 710）适配 **RKSU (`rsuntk/KernelSU`)** 的自定义内核源码仓库。

> [!CAUTION]
> 刷入第三方内核存在风险，请务必提前备份原厂 `kernel` 分区与重要数据。操作不当造成的设备损坏由使用者自行承担。

---

## 主要特性

- **内核版本**：`4.9.148-RKSU-Thomas (HarmonyOS@localhost)`
- **集成 RKSU (`rsuntk/KernelSU`)**：
  - 采用 **系统调用表 Hook（`CONFIG_KSU_TAMPER_SYSCALL_TABLE=y`）+ LSM Hook（`CONFIG_KSU_LSM_SECURITY_HOOKS=y`）**，不依赖华为 4.9 存在缺陷的 `kprobes`。
  - 内置 **按键安全模式**：开机阶段连续按 **3 次音量上或音量下键**，可自动禁用全部模块安全开机。
  - 已适配华为 4.9 定制 SELinux 结构体（`type_attr_map`、`ebitmap_init`）与随机数接口（`get_random_int`）。
- **解除华为反 Root / 防篡改限制**：已关闭 `HISI_SELINUX_PROT`、`HISI_RO_LSM_HOOKS`、`HISI_EARLY_RODATA_PROTECTION`、`HISI_HHEE`、`HW_ROOT_SCAN`、`TEE_ANTIROOT_CLIENT`、`HUAWEI_EIMA`、`DM_VERITY`、`DM_VERITY_AVB` 等配置。
- **网络优化**：开启 **TCP BBR** 拥塞控制（默认启用 `bbr`）与 `FQ` / `FQ_CODEL` 队列调度。
- **SELinux 可切换（`CONFIG_SECURITY_SELINUX_DEVELOP=y`）**：
  - `JDN2_HarmonyOS2.0_RKSU.img`：默认 **Enforcing**（原厂 HarmonyOS 2 日常使用，进系统后支持 `setenforce 0` 临时切换调试）。
  - `JDN2_HarmonyOS2.0_RKSU_PM.img`：开机默认 **Permissive**（供刷入 GSI / 非原厂系统调试使用；原厂未解密 DATA 请勿直接刷入 `_PM` 版）。
- **编译修复**：修复宿主高版本 GCC（GCC 10+）编译 `scripts/dtc` 的 `yylloc` 重复定义，以及 Wi-Fi 版平板关闭 `CONFIG_HUAWEI_BASTET_COMM_NEW` 时的 `bastet` 链接错误。

---

## 目录结构

```text
.
├── kernel/          # 华为 JDN2-W09HN 4.9.148 内核源码（含已适配的 KernelSU/kernel）
├── scripts/
│   ├── flash_kernel.sh     # 仅替换 kernel 分区脚本（MT 管理器 Root 执行）
│   └── clean_old_ksu.sh    # 彻底清空旧 /data/adb 配置并刷入新内核脚本
├── build.sh         # 一键编译并打包 Enforcing / Permissive 双版本镜像
└── README.md
```

---

## 编译方法

### 1. 准备依赖与工具链
- 推荐 Linux 环境（Ubuntu / WSL2），需安装常规内核编译依赖及 **Python 2.7**（华为 4.9 部分脚本依赖 Python 2）。
- 下载 Android 9 `aarch64-linux-android-4.9` 交叉编译器并解压至 `toolchain/aarch64-linux-android-4.9/`：
  ```bash
  mkdir -p toolchain/aarch64-linux-android-4.9
  curl -fL "https://android.googlesource.com/platform/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/+archive/refs/heads/pie-release.tar.gz" -o toolchain/gcc49.tar.gz
  tar -xzf toolchain/gcc49.tar.gz -C toolchain/aarch64-linux-android-4.9
  ```
- 如系统默认 `python` 为 Python 3，可创建局部软链：
  ```bash
  mkdir -p toolchain/bin
  ln -sf "$(which python2.7)" toolchain/bin/python
  ```

### 2. 一键编译与打包
```bash
chmod +x build.sh
./build.sh
```
编译产物将输出至 `release/` 目录：
- `release/JDN2_HarmonyOS2.0_RKSU.img`
- `release/JDN2_HarmonyOS2.0_RKSU_PM.img`

---

## 刷入与使用说明

### 刷入内核
- **方式一（Fastboot）**：
  ```bash
  fastboot flash kernel JDN2_HarmonyOS2.0_RKSU.img
  ```
- **方式二（已有 Root 时）**：将 `scripts/flash_kernel.sh` 与镜像放在平板同一目录，使用 MT 管理器以 Root 权限执行后手动重启。

### 管理器与模块注意事项
1. **配套管理器**：RKSU 内置认可官方 `KernelSU`、`MidoriSU` 等签名。Android 10（HarmonyOS 2）推荐使用官方 **KernelSU v3.1.0**（`minSdk=26`）或 **MidoriSU**（`minSdk=29`）。
2. **元模块（Metamodule）**：如需刷入修改 `/system` 等分区的模块，需先在管理器内安装一个元模块（如官方 `meta-overlayfs` 或 Magic Mount 类元模块）并重启。
3. **HarmonyOS 2 安装 LSPosed / Vector 必看**：
   - 本机型 HarmonyOS 2 启用了华为方舟编译器（Maple 引擎，`libmapleservices.so`），`services.jar` 无 `classes.dex`。
   - LSPosed / Vector 的安装脚本会在检测到 `ro.maple.enable=1` 时自动往模块的 `system.prop` 追加 `ro.maple.enable=0`，导致 `SystemServer` 找不到类而卡开机。
   - **处理方式**：刷入 LSPosed / Vector 后**先不要重启**，删除该模块 `system.prop` 中的 `ro.maple.enable=0` 后再重启。

---

## 鸣谢与协议

- 华为开源中心（`JDN2-W09HN_02_HarmonyOS_opensource`）
- [rsuntk/KernelSU](https://github.com/rsuntk/KernelSU)（RKSU）
- [tiann/KernelSU](https://github.com/tiann/KernelSU)

本仓库内核源码遵循 **GPL-2.0** 开源协议。
