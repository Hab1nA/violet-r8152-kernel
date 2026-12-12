# violet-r8152-kernel

Xiaomi Redmi Note 7 Pro (`violet`) 的 Linux 4.14.366 内核构建，**启用 Realtek RTL8152/RTL8153 USB 有线网卡**。

用来解决 DerpFest v16.2 官方内核 `# CONFIG_USB_RTL8152 is not set` 导致 RTL8153 网卡只能枚举、不生成 `eth0` 的问题。

## 环境

- 设备：Xiaomi Redmi Note 7 Pro（`violet`，SM6150）
- ROM：DerpFest v16.2-20260617-Official-Stable（Android 16，vendor MIUI 12.5.1.0.QFHINXM）
- 内核：`4.14.366-openela-xcalibur️-5.4`，构建于 2026-12-12
- 源码：<https://github.com/Justadeayo/android_kernel_xiaomi_violet>
  - 分支：`sixteen`
  - 提交：`8bd37b072076bac61855ab3164aa25707dea23b5`
  - 该提交的 `Makefile` 为 `4.14.366-openela`

## 改了什么

以仓库自带的 `arch/arm64/configs/vendor/violet-perf_defconfig` 为基础，只改配置，不改源码：

```text
CONFIG_USB_NET_DRIVERS=y      # 打开 USB 网络驱动菜单
CONFIG_USB_USBNET=y           # USB net core
CONFIG_USB_RTL8152=y          # RTL8152/RTL8153 内置进内核
CONFIG_DEBUG_INFO=n           # 缩短编译、减小体积，不影响运行
```

最终配置见 [`config/4.14.366-openela-violet-r8152.config`](config/4.14.366-openela-violet-r8152.config)。

> 注意：不要直接拿设备上运行内核的 `/proc/config.gz` 来编译这棵树。
> 它与该提交的源码不匹配：会触发 `security/smack/smack_lsm.c` 的 `isp` 变量编译错误，并且缺少 `CONFIG_BPF_JIT_ALWAYS_ON`。
> 正确做法是用 `violet-perf_defconfig` + 上面几个开关。

## 产物

- [`artifacts/Image.gz`](artifacts/Image.gz)：约 17 MB，gzip 压缩的内核
- [`checksums.txt`](checksums.txt)：sha256

内核中已确认包含 r8152：

```bash
grep -i r8152 out/System.map | head
# ffffff8010a734f4 t r8152_poll
# ...
```

## 从源码复现

在 Ubuntu 22.04/24.04 或 WSL2 中：

```bash
sudo apt-get install -y build-essential bc bison flex libssl-dev libelf-dev \
  cpio zstd lz4 ccache clang-14 lld-14 llvm-14 \
  gcc-aarch64-linux-gnu gcc-arm-linux-gnueabi

git clone --depth 1 --branch sixteen \
  https://github.com/Justadeayo/android_kernel_xiaomi_violet.git
cd android_kernel_xiaomi_violet
git fetch --depth 1 origin 8bd37b072076bac61855ab3164aa25707dea23b5
git checkout FETCH_HEAD

mkdir -p out
cp /path/to/4.14.366-openela-violet-r8152.config out/.config
make O=out ARCH=arm64 olddefconfig

export PATH=/usr/lib/llvm-14/bin:$PATH
make -j"$(nproc)" O=out ARCH=arm64 \
  CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
  CROSS_COMPILE=aarch64-linux-gnu- \
  CROSS_COMPILE_ARM32=arm-linux-gnueabi- \
  LLVM=1 LLVM_IAS=1 Image.gz
```

或者直接用仓库里的 [`build.sh`](build.sh)：

```bash
./build.sh /path/to/android_kernel_xiaomi_violet
```

## 替换进 boot 镜像（保留 Magisk）

**不要直接把 Image.gz 刷进 boot 分区**。boot 镜像里还有 Magisk 的 ramdisk，需要用 `magiskboot` 只替换 kernel：

```bash
# 1. 备份当前 boot（在手机上，root shell）
dd if=/dev/block/by-name/boot of=/sdcard/Download/boot-backup.img bs=1M

# 2. 解包当前 boot
magiskboot unpack boot-backup.img          # 得到 raw kernel / ramdisk.cpio / kernel_dtb

# 3. 用新内核替换，重新打包
gzip -dc Image.gz > kernel
magiskboot repack boot-backup.img new-boot.img

# 4. 检查 ramdisk 大小没有变化（Magisk 保留）
magiskboot unpack new-boot.img | grep -E 'KERNEL_SZ|RAMDISK_SZ|KERNEL_FMT'
```

确认 `RAMDISK_SZ` 与备份时一致后：

```bash
dd if=new-boot.img of=/dev/block/by-name/boot bs=1M
sync
reboot
```

也可以进 OrangeFox Recovery → Install Image → 选择 `new-boot.img`，目标选 `Boot`。

## 验证

```bash
uname -a
# Linux localhost 4.14.366-openela-xcalibur️-5.4 ...

ls /sys/class/net/eth0
cat /sys/class/net/eth0/carrier    # 1
cat /sys/class/net/eth0/speed      # 1000

dmesg | grep -i r8152
# usbcore: registered new interface driver r8152
# r8152 1-1.4:1.0 eth0: v1.09.9
# r8152 1-1.4:1.0 eth0: carrier on

curl -s --interface eth0 -o /dev/null -w '%{http_code}\n' \
  http://connect.rom.miui.com/generate_204
# 204
```

## 已知注意事项

1. **`/proc/config.gz` 可能仍显示 `# CONFIG_USB_RTL8152 is not set`**。这是 IKCONFIG 嵌入了旧 defconfig 的值，属于显示问题；驱动实际已经内置（以 `System.map`/`dmesg`/`eth0` 为准）。
2. 本内核基于维护者的 `perf_defconfig`，与 ROM 原厂内核配置有差异：Smack 关闭（Android 使用 SELinux，仍为 **Enforcing**）、模块签名关闭。Android 安全补丁级别不受影响（2026-06-01）。
3. ROM 自带的 `wireguard.ko` 因签名/CRC 不匹配无法加载；当前系统未使用内核模块，Tailscale 使用 userspace 模式。
4. 只适用于 `violet` + DerpFest v16.2 这一代；刷之前务必备份 boot，出问题可在 OrangeFox 里刷回。
5. 未来做 ROM OTA 会覆盖 boot 分区，需要重新替换内核。

## License

内核本身为 **GPL-2.0**。对应的完整源码是上游仓库在上述提交处的代码，配合本仓库的配置文件即可复现；本仓库只包含配置、构建脚本和构建产物，不包含内核源码的修改。
