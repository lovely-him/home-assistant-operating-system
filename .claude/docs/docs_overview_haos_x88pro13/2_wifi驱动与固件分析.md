# Stage 2: WiFi 驱动与固件分析

## 芯片信息

| 属性 | 值 |
|------|-----|
| 芯片型号 | Seekwave SV6160LITE |
| 固件标识 | SWT6621S |
| 接口 | SDIO 2.0 |
| SDIO Vendor ID | 0x1ffe |
| SDIO Device ID | 0x6621 |
| 主线 Linux 驱动 | **无** |

识别来源: UART 启动日志 `stage0_uart_StartupLog-1-常规.log` 第 912-960 行:
```
[SKWSDIO INFO] skw_sdio_probe: func->class=0, vendor=0x1ffe, device=0x6621, func_num=0x0001
[SKWSDIO INFO] check_chipid: Chip id:SV6160LITE used SDIO20
[SKWSDIO INFO] skw_sdio_probe: SV6160LITE chip
```

ADB 终端确认:
```
console:/ $ lsmod | grep -iE 'skw|swt|seekwave'
swt6621s_wifi         540672  0
skw_sdio_lite         159744  8
```

## 设备上的驱动模块

位于 `/vendor_dlkm/lib/modules/`, 编译目标内核: 5.10.157+ (Rockchip vendor BSP)

| 模块文件 | 大小 | 运行时状态 | 说明 |
|---------|------|-----------|------|
| `swt6621s_wifi.ko` | 924 KB | 已加载, 0 依赖 | 主 WiFi 驱动 |
| `skw_sdio_lite.ko` | 320 KB | 已加载, 8 依赖 | SDIO 精简传输层 |
| `skw_sdio.ko` | 251 KB | 未加载 | SDIO 完整传输层 (备用) |
| `skw.ko` | 696 KB | 未加载 | 核心模块 (备用) |

实际加载链: `skw_sdio_lite` → `swt6621s_wifi`

驱动版本 (dumpsys wifi): `2.0.250611.022f652`
固件版本 (dumpsys wifi): `rev36403-rev36425`

注: 同目录下还有其他 WiFi 芯片的驱动 (通用固件, 按硬件自动选择):
- `8723cs.ko` (Realtek RTL8723CS)
- `aic8800_bsp.ko` + `aic8800_btlpm.ko` + `aic8800_fdrv.ko` (AIC8800)
- `bcmdhd.ko` (Broadcom)
- `ssv6x5x.ko` (South Silicon Valley)

## 设备上的固件文件

位于 `/vendor/etc/firmware/`

### 核心固件 (启动时加载)
| 文件 | 说明 |
|------|------|
| `SWT6621S_DRAM_SDIO.bin` | DRAM 固件 (芯片主程序) |
| `SWT6621S_IRAM_SDIO.bin` | IRAM 固件 (芯片引导程序) |
| `SWT6621S_NV_SDIO.bin` | NV 配置 (校准参数) |
| `SWT6621S_NV_SDIO.ini` | NV 配置 (文本格式) |

### 校准/配置变体
| 文件 | 说明 |
|------|------|
| `SWT6621S_NV_SDIO_ALONE.bin` | 独立天线模式 NV |
| `SWT6621S_NV_SDIO_SHARE.bin` | 共享天线模式 NV |
| `SWT6621S_NV_for_test_alone.bin` | 测试用 NV (独立天线) |
| `SWT6621S_NV_for_test_share.bin` | 测试用 NV (共享天线) |
| `SWT6621S_SEEKWAVE_R00000.bin` + `.ini` | 校准数据 rev0 |
| `SWT6621S_SEEKWAVE_R00001.bin` + `.ini` | 校准数据 rev1 |
| `SWT6621S_SEEKWAVE_R04000.bin` + `.ini` | 校准数据 rev4000 |
| `SWT6621S_SEEKWAVE_R04001.bin` + `.ini` | 校准数据 rev4001 |

### 蓝牙配置
| 文件 | 说明 |
|------|------|
| `/vendor/etc/bluetooth/skwbt.conf` | Seekwave 蓝牙配置 |

## 提取方法

### 方法 1: 通过串口终端 (当前连接方式)

固件文件可通过 base64 编码传输:
```bash
# 在机顶盒串口终端执行, 逐个提取
base64 /vendor/etc/firmware/SWT6621S_DRAM_SDIO.bin
base64 /vendor/etc/firmware/SWT6621S_IRAM_SDIO.bin
base64 /vendor/etc/firmware/SWT6621S_NV_SDIO.bin
# 在电脑端将输出保存并解码: echo "<base64>" | base64 -d > file.bin
```

驱动模块:
```bash
base64 /vendor_dlkm/lib/modules/swt6621s_wifi.ko
base64 /vendor_dlkm/lib/modules/skw_sdio_lite.ko
base64 /vendor_dlkm/lib/modules/skw_sdio.ko
base64 /vendor_dlkm/lib/modules/skw.ko
```

### 方法 2: 从固件镜像 super.img 提取

```bash
# 1. 转换 sparse image 为 raw image (已完成)
simg2img super.img /tmp/x88pro13_super_raw.img

# 2. 需要 lpunpack 解包 super 分区 (Ubuntu 22.04 无此包)
#    安装: 从 Android platform-tools 获取, 或用 Python 实现
lpunpack /tmp/x88pro13_super_raw.img /tmp/super_parts/

# 3. 挂载 vendor 分区提取固件
sudo mount /tmp/super_parts/vendor.img /mnt/vendor
cp /mnt/vendor/etc/firmware/SWT6621S_* ./firmware/

# 4. 挂载 vendor_dlkm 分区提取驱动模块
sudo mount /tmp/super_parts/vendor_dlkm.img /mnt/vendor_dlkm
cp /mnt/vendor_dlkm/lib/modules/skw*.ko ./modules/
cp /mnt/vendor_dlkm/lib/modules/swt6621s_wifi.ko ./modules/
```

### 方法 3: 通过 ADB (需 USB 数据线连接)

```bash
adb pull /vendor/etc/firmware/SWT6621S_DRAM_SDIO.bin ./firmware/
adb pull /vendor/etc/firmware/SWT6621S_IRAM_SDIO.bin ./firmware/
adb pull /vendor/etc/firmware/SWT6621S_NV_SDIO.bin ./firmware/
adb pull /vendor_dlkm/lib/modules/swt6621s_wifi.ko ./modules/
adb pull /vendor_dlkm/lib/modules/skw_sdio_lite.ko ./modules/
adb pull /vendor_dlkm/lib/modules/skw_sdio.ko ./modules/
adb pull /vendor_dlkm/lib/modules/skw.ko ./modules/
```

## 驱动源码搜索结果

已搜索以下位置, **均未找到** Seekwave 驱动源码:

| 搜索位置 | 结果 |
|---------|------|
| `rockchip-linux/kernel` develop-5.10 `drivers/net/wireless/` | ❌ 无 seekwave 目录 |
| `armbian/linux-rockchip` rk-6.1-rkr5.1 `drivers/net/wireless/` | ❌ GitHub file finder 搜索 "skw" 无结果 |
| GitHub 全站搜索 "seekwave sv6160 driver" | ❌ 无公开源码仓库 |

结论: Seekwave WiFi 驱动是**闭源私有**的, 不在任何公开内核仓库中。
`.ko` 模块由芯片厂商 Seekwave 提供给方案商, 以预编译二进制形式集成到固件中。

## 社区参考项目: joilg/x88pro

项目地址: [github.com/joilg/x88pro](https://github.com/joilg/x88pro)

### 项目概况
- 专门为 X88Pro13 制作的 Armbian 补丁项目
- 使用 Armbian vendor 内核 6.1 (`rk35xx-vendor-6.1` 分支)
- 声称 "HDMI, LAN, WiFi is OK" (Armbian build v26.2.0-trunk.410)

### WiFi 相关文件
- `userpatches/overlay/usr/firmware/` — 包含 Seekwave 固件文件 (已确认与设备上的 `SWT6621S_*.bin` 命名不同, 参考价值有限)
- `userpatches/overlay/etc/modules-load.d/skw.conf` — 模块加载列表:
  ```
  skw_sdio
  skw_bootcoms
  skw
  ```
- `userpatches/overlay/etc/modprobe.d/skw.conf` — 模块参数:
  ```
  options skw_sdio bind_device=6160
  options skw mac='001A2B3C4D5E'
  ```
- `userpatches/kernel/rk35xx-vendor-6.1/dt/rk3528-x88pro.dts` — 自定义设备树, 包含:
  - `seekwcn_boot` 节点, compatible = `"seekwave,sv6160"`
  - `wifi_chip_type = "AIC8801"` (注释中也提到 SV6160)
- `seekwave.sh` 和 `seekwave_dkms.sh` — **空文件** (0 bytes), 未完成

### 关键结论
joilg/x88pro 的 WiFi 功能基于 `radxa-aic8800` 扩展 (板配置文件 `x88pro.tvb` 中 `enable_extension "radxa-aic8800"`, `AIC8800_TYPE="sdio"`), 即 AIC8800 芯片驱动。

该项目声称的 "WiFi is OK" 是针对 AIC8800 芯片 (v1.2 版本的 LGX8800D 模块), **不适用于我们 v1.7 的 Seekwave SV6160LITE**。

项目中的 `skw.conf` 配置和 Seekwave 固件文件是为 Seekwave 芯片准备的, 但:
- `seekwave.sh` 和 `seekwave_dkms.sh` 均为空文件 (0 bytes)
- `armbian/linux-rockchip` rk-6.1-rkr5.1 内核树中无 skw 驱动源码
- 驱动 `.ko` 模块不在项目仓库中

结论: Seekwave WiFi 驱动在 joilg/x88pro 项目中**从未实际工作过**。

### joilg/x88pro 中的固件文件 (仅供参考, 未保留本地副本)

该项目 `userpatches/overlay/usr/firmware/` 中包含以下文件:

| 文件 | 大小 | 说明 |
|------|------|------|
| `RAM_RW_KERNEL_DRAM.bin` | 232 KB | Seekwave DRAM 固件 |
| `ROM_EXEC_KERNEL_IRAM.bin` | 481 KB | Seekwave IRAM 固件 |
| `EA6521QF_SEEKWAVE_R00005.bin` | 427 B | EA6521QF 校准数据 |
| `EA6521QT_SEEKWAVE_R00005.bin` | 428 B | EA6521QT 校准数据 |
| `EA6621QT_SEEKWAVE_R00005.bin` | 428 B | EA6621QT 校准数据 |
| `EA6621Q_SEEKWAVE_R00005.bin` | 428 B | EA6621Q 校准数据 |
| `ssv6051-sw.bin` | 80 KB | SSV6051 固件 (非 Seekwave, 另一芯片) |
| `ssv6051-wifi.cfg` | 2.5 KB | SSV6051 配置 |
| `ssv6x5x-wifi.cfg` | 2.0 KB | SSV6x5x 配置 |

这些文件与设备上的 `SWT6621S_*.bin` 命名不同。
在没有驱动源码的情况下, 这些固件文件单独无法使用, 已移除本地副本。

## X88Pro13 WiFi 模块与芯片的关系

WiFi 模块型号 (PCB 丝印) 和内部芯片型号是不同层级的标识:

```
EA6521QF (模块型号, PCB 丝印)
  └── Seekwave SV6160LITE (内部芯片, 驱动识别)
        └── SWT6621S (固件/驱动标识符)
              └── LGX6621QF-S (固件文件名中的模块标识)
```

joilg/x88pro 项目中的校准文件 `EA6521QF_SEEKWAVE_R00005.bin` 等,
就是按模块型号命名的 Seekwave 芯片校准数据。

## X88Pro13 不同版本的 WiFi 模块

来源: [Armbian 论坛](https://forum.armbian.com/topic/37232-rupa-x88-pro-13-rk3528-board-with-images/)

| 板版本 | WiFi 模块 (PCB 丝印) | 内部芯片 | 驱动 | Armbian 状态 |
|--------|---------------------|---------|------|-------------|
| **v1.7 (我们的设备, D4, 2025-07-30)** | EA6521QF | Seekwave SV6160LITE | skw_sdio + swt6621s_wifi | ❌ 驱动闭源 |
| v1.2 | LGX8800D | AIC8800 系列 | aic8800_fdrv | ✅ 可用 (radxa-aic8800 扩展) |
| v1.4 | EA6521 | 可能也是 Seekwave SV6160 | 未知 | ❌ 论坛报告不可用 |

注: DTS compatible 字符串 `rockchip,rk3528-hugsun-x88pro-ddr4-v10` 中的 "v10" 是设备树板型标识, 不是 PCB 版本号。

注: v1.4 的 EA6521 模块和我们的 EA6521QF 可能是同系列模块 (内部都是 Seekwave 芯片),
论坛用户未深入到芯片层面识别。v1.4 论坛报告 WiFi 不可用, 与我们的情况一致 (Seekwave 驱动闭源)。

## 当前决策

**暂时放弃 WiFi 功能, 使用有线以太网。**

理由:
1. Seekwave 驱动闭源, 无法为主线内核重新编译
2. 设备上的 `.ko` 模块仅适用于 kernel 5.10.157, 无法在主线 6.18 上加载
3. Home Assistant 主要依赖有线网络, WiFi 非核心需求
4. 设备有 100M 以太网口, 满足 Home Assistant 带宽需求

### 未来恢复 WiFi 的可能路径
1. 等待 Seekwave 开源驱动 (可能性低)
2. 使用 Armbian vendor 6.1 内核而非主线内核 (需要大量 HAOS 适配)
3. 使用 USB WiFi 适配器替代 (Realtek/Atheros 等有主线驱动的芯片)
4. 联系 Seekwave 获取驱动源码 (需要 NDA)
