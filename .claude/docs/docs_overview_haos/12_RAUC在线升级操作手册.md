# RAUC 在线升级操作手册

> 日期：2026-03-24
> 适用：HAOS 全板（Rock 3C、Orange Pi 3B、X88Pro13 等）
> RAUC 版本：1.13（`buildroot/package/rauc/rauc.mk`）

## 1. 前提条件

### 1.1 构建产物

构建完成后在 `output/images/` 下生成两个文件：

| 文件 | 用途 |
|------|------|
| `haos_<board>-<ver>.img.xz` | 全量刷机镜像 |
| `haos_<board>-<ver>.raucb` | OTA 增量升级包（含 boot、kernel、rootfs、spl） |

`.raucb` 包经 `/build/key.pem` 签名，设备端使用 `/etc/rauc/keyring.pem`（来源 `buildroot-external/ota/dev-ca.pem`）验证。开发构建使用 dev-ca 签名，设备 keyring 包含 dev-ca，签名验证自动通过。

### 1.2 网络

开发机与设备在同一子网。HAOS 的有线网口名为 `end0`（非 `eth0`），通过以下方式获取 IP：

```bash
# 串口执行
ip -4 addr show end0 | grep inet
```

### 1.3 串口

设备串口已通过 USB-UART 连接到开发机（`/dev/ttyUSB0`，1500000 波特率）。OTA 操作全程通过串口执行——HAOS 的 Dropbear SSH 默认未启动（`ConditionFileNotEmpty=/root/.ssh/authorized_keys` 不满足）。

## 2. 操作步骤

### 2.1 在开发机启动 HTTP 服务

```bash
cd /use/him/operating-system-rock3c/output/images
python3 -m http.server 8080 --bind <开发机IP>
```

### 2.2 在设备端下载并安装

通过串口执行以下命令。分两步：先 `curl` 下载到本地，再 `rauc install`。

**不能直接 `rauc install http://...`**：RAUC 1.13 网络模式下载大文件（187MB）会报 `Maximum file size exceeded`，这是 RAUC 的默认下载限制，代码库中无配置项覆盖。

```bash
# 下载到可写的 data 分区（约 50GB 可用空间）
curl -o /mnt/data/haos_rock3c-17.1.raucb http://<开发机IP>:8080/haos_rock3c-17.1.raucb

# 安装（约 30 秒，写入非活跃槽位）
rauc install /mnt/data/haos_rock3c-17.1.raucb

# 清理并重启
rm /mnt/data/haos_rock3c-17.1.raucb
reboot
```

`rauc install` 的输出包含完整的进度信息：

```
0% Installing
10% Determining slot states done.
20% Verifying signature done.
40% Updating slots
55% Copying image to boot.0 done.
70% Copying image to kernel.1 done.
84% Copying image to rootfs.1 done.
99% Copying image to spl.0 done.
100% Installing done.
Installing `/mnt/data/haos_rock3c-17.1.raucb` succeeded
```

### 2.3 重启验证

重启后通过串口登录（root，无密码），执行：

```bash
rauc status | head -15
```

确认 `Booted from` 已切换到另一槽位（如之前 A 现在 B），`Activated` 指向新槽位。

## 3. RAUC 状态查看

### 3.1 rauc status 输出解读

```
=== System Info ===
Compatible:  haos-rock3c
Booted from: kernel.1 (B)        ← 当前启动的槽位

=== Bootloader ===
Activated: kernel.1 (B)          ← 下次启动的槽位

=== Slot States ===
x [kernel.0] (/dev/disk/by-partlabel/hassos-kernel0, raw, inactive)
    bootname: A
    boot status: good
  [rootfs.0] (/dev/disk/by-partlabel/hassos-system0, raw, inactive)

o [kernel.1] (/dev/disk/by-partlabel/hassos-kernel1, raw, booted)
    bootname: B
    boot status: good
  [rootfs.1] (/dev/disk/by-partlabel/hassos-system1, raw, active)
```

| 标记 | 含义 |
|------|------|
| `x` | 已激活（Activated），下次启动将使用此槽位 |
| `o` | 当前启动（Booted） |
| 无标记 | 非活跃 |

### 3.2 A/B 槽位分区映射

| 槽位 | 分区标签 | 内容 |
|------|----------|------|
| boot.0 | `hassos-boot` | 共享 boot 分区（boot.scr、DTB、haos-config.txt） |
| spl.0 | `hassos-boot` | SPL 区域（U-Boot rockchip.bin） |
| kernel.0 (A) | `hassos-kernel0` | 内核镜像 |
| rootfs.0 (A) | `hassos-system0` | 根文件系统（erofs） |
| kernel.1 (B) | `hassos-kernel1` | 内核镜像 |
| rootfs.1 (B) | `hassos-system1` | 根文件系统（erofs） |

`rauc install` 写入当前 **非启动** 的那组槽位（如当前从 A 启动，则写入 B），boot 和 spl 为共享槽位每次都更新。

## 4. 常见问题

| 现象 | 原因 | 解决 |
|------|------|------|
| `Maximum file size exceeded` | `rauc install http://...` 直接下载，RAUC 1.13 有默认大小限制 | 先 `curl` 下载到 `/mnt/data/`，再本地 `rauc install` |
| SSH `Connection refused` | Dropbear 要求 `/root/.ssh/authorized_keys` 存在才启动 | 使用串口操作，或先通过串口写入公钥 |
| `ip addr show eth0` 无结果 | HAOS 有线网口名为 `end0` | 使用 `ip addr show end0` 或 `ip -4 addr show` |
| `rauc install` 报签名验证失败 | `.raucb` 使用的签名证书与设备 `/etc/rauc/keyring.pem` 不匹配 | 确认构建时使用的证书：开发构建用 dev-ca，生产构建用 rel-ca |
