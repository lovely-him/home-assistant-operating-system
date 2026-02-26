# CHANGELOG

本文档记录项目的主要变更历史。

格式说明：
- 按日期倒序排列（最新的在最上面）
- 使用 Conventional Commits 规范分类
- 中英文混排时保持空格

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
