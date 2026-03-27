# CLAUDE.md

本文件为 Claude Code (claude.ai/code) 在此代码库中工作提供指导。

## 项目概述

Home Assistant Operating System 是基于 Buildroot 构建的 Linux 发行版，专为在 Docker 容器中运行 Home Assistant 而优化。支持单板计算机（树莓派、ODROID 等）和 x86-64 UEFI 系统。

## 构建命令

所有构建在 Docker 容器内进行。首先进入构建环境：
```bash
./scripts/enter.sh
```

在容器内执行：
```bash
make <target>           # 构建目标（如 make generic_x86_64）
make <target>-config    # 仅配置 buildroot，不构建
make help               # 列出可用目标
make distclean          # 切换目标前清理
make linux-disclean     # 清理内核
make aic8800-disclean   # 清理软件包
```

可用目标：generic_x86_64, generic_aarch64, rpi3_64, rpi4_64, rpi5_64, odroid_c2, odroid_c4, odroid_m1, odroid_m1s, odroid_n2, khadas_vim3, yellow, green, ova

构建输出目录：`output/`。缓存目录：`~/hassos-cache`（可通过 `CACHE_DIR` 环境变量配置）。

## 测试

使用 pytest + labgrid 进行基于 QEMU 的集成测试：
```bash
cd tests
./run_tests.sh                    # 运行所有测试
pytest --lg-env qemu-strategy.yaml <test_file>  # 运行单个测试
```

## 代码检查

PR 检查使用以下工具：
- hadolint 检查 Dockerfile
- shellcheck 检查 shell 脚本（忽略 buildroot/ 目录）
- `buildroot/utils/check-package --exclude PackageHeader --exclude Upstream --br2-external buildroot-external/package/*/*`

## 架构

```
buildroot/                    # Buildroot 子模块（上游）
buildroot-external/           # Home Assistant OS 定制内容
├── board/                    # 板级后构建脚本和配置
├── configs/                  # 板级 defconfig 文件（*_defconfig）
├── genimage/                 # 磁盘镜像生成配置
├── kernel/                   # 内核版本配置（v6.12.y）
├── ota/                      # RAUC OTA 更新配置
├── package/                  # 自定义软件包（hassio、os-agent 等）
├── patches/                  # 上游软件包补丁
├── rootfs-overlay/           # 覆盖到根文件系统的文件
└── scripts/                  # 构建脚本（post-build.sh、post-image.sh）
```

核心组件：GRUB/U-Boot 引导程序、systemd 初始化系统、Docker 容器引擎、RAUC OTA 更新、AppArmor 安全模块、SquashFS 只读根分区 + ZRAM 临时文件系统。

## 开发注意事项

- 构建前初始化子模块：`git submodule update --init`
- 构建磁盘镜像需要 Docker 特权模式
- 使用 BR2_EXTERNAL 机制进行 Buildroot 定制
- 版本信息位于 `buildroot-external/meta`
