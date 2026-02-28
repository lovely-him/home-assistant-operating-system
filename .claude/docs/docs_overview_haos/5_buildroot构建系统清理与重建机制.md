# Buildroot 构建系统：清理与重建机制

> 日期：2026-02-26
> 基于：Buildroot 2024.08-rc1-4302-g606ff05398（HAOS 使用的版本）
> 源码路径：`buildroot/Makefile`、`buildroot/package/pkg-generic.mk`、`buildroot/package/pkg-utils.mk`

## 1. 核心概念：stamp 文件

Buildroot 通过 stamp 文件（位于 `output/build/<package>/`）跟踪每个包的构建进度。每个包有以下 stamp：

```
.stamp_downloaded    → 源码已下载
.stamp_extracted     → 已解压
.stamp_patched       → 补丁已应用
.stamp_configured    → 已配置
.stamp_built         → 已编译
.stamp_staging_installed → 已安装到 staging（库文件）
.stamp_target_installed  → 已安装到 target
.stamp_host_installed    → 已安装到 host
```

Buildroot 不监控源文件变化，只检查 stamp 文件是否存在。stamp 存在则跳过该步骤。这是理解所有重建行为的基础。

## 2. 三种清理级别

### 2.1 `make distclean`

源码位置：`buildroot/Makefile:1120-1126`

删除整个 `output/` 目录（含 `.config`），等同于全新构建。

**必须使用的场景：切换构建目标。** HAOS 顶层 Makefile（第 45-49 行）会检查 `output/.config` 中的 `BR2_DEFCONFIG` 是否与新目标匹配，不匹配时警告执行 `distclean`。

```bash
# 从 orangepi3b 切换到 rk3528_tvbox_x88pro13
make distclean
make rk3528_tvbox_x88pro13
```

注意：`/cache/dl`（下载缓存）和 `/cache/cc`（ccache）不在 `output/` 内，不会被删除。

### 2.2 `make clean`

源码位置：`buildroot/Makefile:1114-1118`

删除所有构建产物（`build/`、`target/`、`host/`、`images/`），但保留 `.config`。适用于同一目标的完全重建。

### 2.3 包级清理

针对单个包操作，不影响其他包：

| 命令 | 作用 | 删除的 stamp |
|------|------|-------------|
| `make <pkg>-rebuild` | 重新编译并安装 | `.stamp_built` 及之后 |
| `make <pkg>-reconfigure` | 重新配置、编译、安装 | `.stamp_configured` 及之后 |
| `make <pkg>-dirclean` | 删除整个包的源码目录 | 全部（下次构建从解压开始） |

## 3. 各类改动的生效方式

### 3.1 rootfs-overlay（每次构建自动生效）

源码位置：`buildroot/Makefile:798-800`

`BR2_ROOTFS_OVERLAY` 指定的目录在 `target-finalize` 阶段通过 rsync 复制到 target，发生在所有包安装之后、rootfs 镜像生成之前。此步骤没有 stamp 文件，每次 `make` 都会执行。

涉及文件示例：`rootfs-overlay/usr/sbin/hassos-supervisor`、`rootfs-overlay/usr/libexec/hassos-apparmor`

**结论：修改 rootfs-overlay 下的文件后，直接 `make` 即可生效。**

### 3.2 package 脚本（需要包级重建）

`package/hassio/` 下的脚本（`hassio.mk`、`create-data-partition.sh`、`dind-import-containers.sh`、`fetch-container-image.sh`）属于 hassio 包。Buildroot 不监控这些文件的变化，stamp 存在就跳过。

**结论：修改 package 脚本后，需要 `make hassio-dirclean` 或 `make hassio-rebuild` 强制重建。** 但实际上 `make distclean` 后全新构建时不需要额外操作。

### 3.3 内核补丁（需要内核级重建）

源码位置：`buildroot/package/pkg-generic.mk:233-244`

补丁在 `.stamp_extracted` 之后、`.stamp_configured` 之前应用，由 `.stamp_patched` 标记完成。补丁来源按以下顺序搜索：

1. 包自身目录：`buildroot-external/package/linux/`
2. `BR2_GLOBAL_PATCH_DIR` 指定的目录：`buildroot-external/patches/linux/` 和 `board/<board>/patches/linux/`

搜索子目录规则（`pkg-utils.mk:163-170`）：先查 `<dir>/linux/<version>/`，不存在则查 `<dir>/linux/`。

**结论：修改或新增内核补丁后，需要 `make linux-dirclean` 删除内核源码目录，下次构建会重新解压并应用补丁。**

### 3.4 defconfig 改动（需要重新加载配置）

源码位置：`buildroot/Makefile:584-585`

`output/.config` 的时间戳变化会触发 `syncconfig`，自动重新生成 `auto.conf`。但 defconfig 文件本身的变化不会自动同步到 `.config`。

**结论：修改 defconfig 后，需要重新执行 `make <board>-config`（或 `make <board>` 会自动先执行 config）来重新生成 `.config`。**

### 3.5 内核配置片段（需要内核重新配置）

`kernel.config` 等片段通过 `BR2_LINUX_KERNEL_CONFIG_FRAGMENT_FILES` 在内核配置阶段合并。修改后需要：

```bash
make linux-reconfigure
```

## 4. 常见操作速查

| 改了什么 | 需要执行 |
|----------|----------|
| 切换构建目标（如 orangepi3b → x88pro13） | `make distclean && make <new_target>` |
| rootfs-overlay 下的文件 | `make`（自动生效） |
| package/hassio/ 下的脚本 | `make hassio-dirclean && make` |
| 内核补丁（patches/linux/） | `make linux-dirclean && make` |
| 内核配置片段（kernel.config） | `make linux-reconfigure && make` |
| defconfig | `make <board>-config && make` |
| U-Boot 补丁或配置 | `make uboot-dirclean && make` |
| board/meta 文件 | `make`（post-build.sh 每次读取） |
