# CHANGELOG

本文档记录项目的主要变更历史。

格式说明：
- 按日期倒序排列（最新的在最上面）
- 使用 Conventional Commits 规范分类
- 中英文混排时保持空格

---

## 2026-03-28

### 优化改进 (Optimizations)
- opt(systemd): 优化系统启动速度，缩短关键服务超时时间
  - 将 systemd-time-wait-sync 超时从 15s 缩短至 5s
  - 将 NetworkManager-wait-online 超时设为 5s
  - 将 systemd-random-seed 超时设为 5s
  - 将 systemd-resolved 超时设为 5s
  - 无网络或熵源不足时快速继续启动，服务在后台自动恢复

### 重构 (Refactoring)
- refactor(rk3566_dk602): 移除 MIPI DSI 显示支持，切换 USB 为 OTG 模式
  - 删除内核 DRM/VOP2/MIPI DSI 配置
  - 删除 MIPI DSI 面板驱动补丁
  - 移除设备树中的 backlight/panel/vop/dsi 节点
  - USB Type-C 从 host 模式切换为 otg 模式

### 文档更新 (Documentation)
- docs(dk602): 重命名电源调试文档为中文标题，新增 USB Gadget 配置指南
- docs(haos): 完善 RAUC 在线升级操作手册

---

## 2026-03-27

### 新功能 (Features)
- feat(rk3566): 添加 DK602 板级支持与目录结构重构
  - 新增 board/rockchips/rk3566_dk602 完整板级配置 (meta, DTS, kernel.config, uboot.config, boot 脚本, SPL 分区)
  - 新增 MIPI DSI 面板驱动补丁 (DK602 800x1280 面板)
  - 新增 rk3566_dk602_defconfig 构建配置
  - 重构板级目录结构: 将 rk3528/rk3566 板级文件移至 board/rockchips/ 子目录

### 文档更新 (Documentation)
- docs(dk602): 添加 DK602 电源调试文档、设备树文件、串口终端配置

---

## 2026-03-26

### 新功能 (Features)
- feat(rock2a): 添加 Radxa ROCK 2A 板级支持与 AIC8800 USB 驱动
  - 新增 board/radxa/rock2a 板级配置 (meta, cmdline, kernel.config, U-Boot 启动脚本, SPL 分区)
  - 新增 rock2a_defconfig, 加入 CI matrix 构建目标
  - 扩展 aic8800 包支持 USB 模式, 安装 USB 固件并适配板载 AIC8800D80 WiFi/BT
  - 新增 14 个 Linux 内核补丁, 修复 RK3528 USB PHY, 以太网 PHY 复位, USB 3.0 和 WiFi 供电

### 文档更新 (Documentation)
- docs(rock2a): 添加 ROCK 2A 移植系列文档和 Rockchip UART 命名说明

### 其他变更 (Others)
- chore(serial-terminal): 添加 rock2a 串口设备配置, 修正 serial_exec.py 默认日志目录

---

## 2026-03-25

### 新功能 (Features)
- feat(rock3c): 添加 Radxa ROCK 3C (RK3566) 板级支持与 AIC8800 蓝牙服务
  - 新增 board/radxa/rock3c 板级配置 (meta, DTS, kernel.config, uboot.config, boot 脚本, SPL 分区)
  - 新增 rock3c_defconfig 构建配置 (kernel 6.12.67, AIC8800 WiFi/BT, v4l2loopback)
  - 加入 CI matrix 构建目标 (board/radxa)
  - AIC8800 包新增蓝牙 HCI UART 服务 (aic-bluetooth, systemd service, hciattach)
  - AIC8800 固件路径从 aic8800DC 切换至 aic8800D80

### 文档更新 (Documentation)
- docs(rock3c): 添加 Rock 3C 移植完整技术文档 (12 篇, 涵盖 boot chain/defconfig/DTS/kernel/genimage/RAUC/构建验证)
- docs(aic8800): 添加 AIC8800 WiFi-BT 集成指南
- docs(haos): 添加 RAUC 在线升级操作手册和 USB 接口测试方法

### 其他变更 (Others)
- chore(serial-terminal): 添加 rock3c 设备配置, 优化 serial_exec.py 脚本

---

## 2026-03-24

### 新功能 (Features)
- feat(rk3566): 添加 DFAMTB156 板级支持与 AIC8800 WiFi 驱动
  - 新增 board/rk3566_dfamtb156 板级配置 (meta, DTS, kernel.config, uboot.config, boot 脚本)
  - 添加 RK356x SPL loader (v1.18.112)
  - 新增 rk3566_dfamtb156_defconfig 构建配置
  - 新增 aic8800 WiFi 驱动包 (SDIO 接口, 含 4 个修复补丁, 固件安装)
  - 注册 aic8800 包到 Config.in

### 文档更新 (Documentation)
- docs(dfamtb156): 添加移植总览和源码资料索引文档
- docs(haos): 更新 buildroot 构建系统清理与重建机制文档

---

## 2026-03-12

### 文档更新 (Documentation)
- docs(rk3326): 添加智能音响 RK3326 相关技术笔记
  - 新增 RK3326 DDR 查询与 Loader 生成指南 (通过 ADB 查询 LPDDR3 信息, 生成 Maskrom 引导文件)
  - 新增 RK3326 eMMC 完整备份与验证指南 (rkdeveloptool 全盘备份, 分区表解析, 镜像验证)
  - 新增 RK3326/PX30 内核支持分析 (主线内核 6.12.y 支持情况, 设备树兼容性, 驱动状态)

---

## 2026-03-10

### 新功能 (Features)
- feat(orangepi3b): 添加 meshtastic 与 meshtastic-web 软件包, 适配香橙派接口
  - 新增 meshtastic 软件包 (meshtasticd daemon, systemd service)
  - 新增 meshtastic-web 前端软件包
  - 新增依赖库: orcania, ulfius, yder
  - 添加内核补丁启用 SPI3 和 UART7 接口 (适配 Meshtastic 硬件)
  - 新增 meshtasticd 配置文件 (config.yaml)
  - 更新 orangepi3b_defconfig 启用相关软件包

### 文档更新 (Documentation)
- docs: 新增 meshtastic 相关开发文档 (x86_64 编译实践, buildroot 包开发, 硬件外设匹配, web 客户端扩展等)
- docs: 新增 HAOS 宿主机 SSH 访问指南及 Core 容器启动失败诊断文档

---

## 2026-03-06

### 新功能 (Features)
- feat(board): 添加 Loader 和 DDR 相关 bin 文件, rk3528 usb 设备树调整
  - 新增 Orange Pi 3B loader: rk3566_spl_loader_1056MHz_v1.10.bin
  - 新增 RK3528 loader: rk3528_spl_loader_786MHz_v1.11.106.bin
  - 新增 RK3528 DDR bin: rk3528_ddr_786MHz_v1.11_modified.bin
  - RK3528 设备树启用 USB 2.0 PHY (u2phy_otg) 和 XHCI 主机控制器
  - RK3528 内核配置启用 USB Gadget 和 Mass Storage 支持
  - 新增 serial-terminal skill (串口终端工具)

### 文档更新 (Documentation)
- docs: 新增 HACN 项目文档 (Linux 发行版概念解析, 三大构建仓库对比分析)
- docs: 新增 X88Pro13 相关文档 (eMMC 启动, USB 功能, HDMI 支持方案等)
- docs: 新增 Matter 设备配网与控制指南
- docs: 清理临时日志文件和设备树文件

---

## 2026-02-28

### 新功能 (Features)
- feat(rk3528): 添加 X88Pro13 (RK3528) TV Box 完整板级支持
  - 新增 board/rk3528_tvbox_x88pro13 板级配置 (meta, boot-env, kernel.config, uboot.config 等)
  - 添加 13 个 Linux 内核补丁 (USB 2.0 PHY, DWC3, power domain)
  - 新增 rk3528_tvbox_x88pro13_defconfig 构建配置
  - 加入 CI matrix 构建目标

### 重构 (Refactoring)
- refactor(hassio): 容器镜像官方化, supervisor 镜像源从 ghcr.io/lovely-him 切换至 ghcr.io/home-assistant
- refactor(hassio): 版本服务器从 lovely-him.github.io/version 切换至 version.home-assistant.io
- refactor(hassio): SUPERVISOR_MACHINE 统一使用 qemuarm-64 通用机型

### 其他变更 (Others)
- chore(docker): 添加 Docker 失败不重启调试配置 (no-reboot.conf)
- docs: 重组文档目录结构, 按板级分类 (orangepi3b, x88pro13)
- docs: 新增 X88Pro13 设备树分析/WiFi 驱动分析/容器镜像官方化等文档

---

## 2026-02-26

### 新功能 (Features)
- feat(docker): 添加 Docker Hub 镜像加速配置, 在 daemon.json 中新增 6 个国内 registry-mirrors

### 文档更新 (Documentation)
- docs: 新增 HAOS 定制笔记 (Docker 镜像加速配置, SUPERVISOR_MACHINE 与容器镜像源)
- docs: 新增 HACN 项目概述文档 (7 篇, 涵盖项目对比/网络优化/OTA/Supervisor/启动优化/板级支持/可复用性)

---

## 2026-02-25

### 新功能 (Features)
- feat(orangepi3b): 新增 Orange Pi 3B 板级支持，包含 U-Boot/内核配置、固件及 defconfig
- feat(orangepi3b): 将 orangepi3b 加入 CI matrix 构建目标
- feat(hassio): 新增 HASSIO_CORE_FULL 选项，支持预装完整 Core 镜像，跳过首次联网拉取

### 优化改进 (Optimizations)
- opt(hdd-image): 扩大 DATA 分区大小从 1280M 至 2048M

### 其他变更 (Others)
- chore(hassio): 将版本服务器 URL 替换为自定义镜像源 (lovely-him.github.io/version)
- chore(hassio): 将 supervisor 镜像仓库替换为 ghcr.io/lovely-him
- docs: 新增 CLAUDE.md 项目工作指南及 .claude/ 文档目录

---
