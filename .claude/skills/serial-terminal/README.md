# Serial Terminal Skill

通过串口与嵌入式设备进行交互的 Claude Code 技能。

## 快速开始

### 1. 安装依赖

```bash
pip install pyserial
```

### 2. 检查串口

```bash
python3 scripts/list_ports.py
```

### 3. 使用技能

```bash
/serial-terminal "cat /proc/version"
```

## 文件结构

```
serial-terminal/
├── SKILL.md              # 技能定义（主文件）
├── README.md             # 本文件
├── config.yaml           # 默认配置
├── examples.md           # 详细使用示例
├── scripts/
│   ├── serial_exec.py    # 核心执行脚本
│   └── list_ports.py     # 列出可用串口
├── devices/              # 设备配置文件
│   └── x88pro13.yaml     # X88Pro13 示例配置
└── log/                  # 日志目录（自动创建）
```

## 功能特性

- ✅ 自动发现串口设备
- ✅ 支持多种波特率
- ✅ 智能提示符识别
- ✅ 命令执行前用户确认
- ✅ 自动记录日志
- ✅ 清理 ANSI 转义序列
- ✅ 设备配置文件支持
- ✅ 命令历史记录

## 支持的设备

- 嵌入式 Linux（Buildroot、Yocto、OpenWrt）
- RTOS 设备（FreeRTOS、Zephyr）
- 开发板（ESP32、STM32、Rockchip）
- 任何具有串口终端的设备

## 配置

### 全局配置（config.yaml）

```yaml
default_baudrate: 115200
default_timeout: 5.0
default_prompt: '[#$>]'
```

### 设备配置（devices/<name>.yaml）

```yaml
name: MyDevice
port: /dev/ttyUSB0
baudrate: 115200
timeout: 5.0
prompt: '[#$>]'
```

## 常见问题

### 串口权限错误

```bash
sudo usermod -a -G dialout $USER
# 然后重新登录
```

### pyserial 未安装

```bash
pip install pyserial
```

### 设备无响应

- 检查波特率是否正确
- 检查设备是否启动
- 检查串口连接

## 文档

- [SKILL.md](SKILL.md) - 完整的技能定义和执行流程
- [examples.md](examples.md) - 详细的使用示例和故障排查

## 版本

- **版本**: 1.0
- **创建**: 2026-03-03
- **维护者**: 建豪 (JianHao)

## 许可

与 Home Assistant Operating System 项目保持一致
