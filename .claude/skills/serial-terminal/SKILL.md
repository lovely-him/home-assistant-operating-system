---
name: serial-terminal
description: Execute commands on serial-connected devices (embedded Linux, RTOS, development boards). Use when you need to query device information, check logs, or run diagnostic commands via UART/serial port.
allowed-tools: Bash(python *), Read, Write, AskUserQuestion
disable-model-invocation: false
user-invocable: true
argument-hint: [command] [--port PORT] [--baudrate BAUDRATE]
---

# Serial Terminal Skill

通过串口与嵌入式设备进行交互，自动执行命令并记录日志。代替手动"查询-复制-粘贴"的工作流程。

## 使用场景

- 查询设备信息（内核版本、系统状态、硬件配置）
- 检查设备日志和运行状态
- 执行诊断命令
- 调试嵌入式 Linux、RTOS 或开发板

## 支持的设备类型

- 嵌入式 Linux（Buildroot、Yocto、OpenWrt）
- RTOS 设备（FreeRTOS、Zephyr）
- 开发板调试接口（ESP32、STM32、Rockchip）
- 任何具有串口终端的设备

## 执行流程

### 1. 前置检查：Python 环境和依赖

**步骤 a - 检查 Python 环境**

1. 尝试运行 `python3 --version`
2. 如果失败，尝试 `python --version`
3. 如果都失败，报错并停止

**步骤 b - 检查 pyserial 库**

1. 运行 `python3 -c "import serial; print(serial.__version__)"`
2. 如果失败，提示用户安装：`pip install pyserial`

### 2. 列出可用串口

```bash
python3 .claude/skills/serial-terminal/scripts/list_ports.py
```

**输出示例**：
```
Available serial ports:
  [0] /dev/ttyUSB0 - USB Serial Port
  [1] /dev/ttyACM0 - USB ACM Device
```

### 3. 选择串口和配置

**如果用户提供了 `--port` 参数**：
- 直接使用指定的串口

**如果未提供 `--port` 参数**：
- 如果只有 1 个串口：自动选择
- 如果有多个串口：使用 `AskUserQuestion` 让用户选择
- 如果没有串口：报错并停止

**波特率选择**：
- 如果用户提供了 `--baudrate` 参数：使用指定值
- 否则使用默认值 115200（可在 config.yaml 中配置）

**设备配置文件**（可选）：
- 检查 `devices/` 目录是否有匹配的设备配置
- 如果有，使用配置文件中的参数（串口、波特率、提示符）

### 4. 确认命令执行

使用 `AskUserQuestion` 向用户确认：
- 要执行的命令
- 串口路径
- 波特率
- 超时时间

**示例确认信息**：
```
即将执行串口命令：
  命令: cat /proc/version
  串口: /dev/ttyUSB0
  波特率: 115200
  超时: 5.0 秒

是否继续？
```

### 5. 执行串口命令

```bash
python3 .claude/skills/serial-terminal/scripts/serial_exec.py \
  --port /dev/ttyUSB0 \
  --baudrate 115200 \
  --command "cat /proc/version" \
  --timeout 5.0 \
  --log-dir .claude/skills/serial-terminal/log
```

**脚本功能**：
1. 打开串口连接
2. 发送命令（自动添加换行符）
3. 等待设备响应（检测提示符或超时）
4. 清理输出（移除 ANSI 转义序列、控制字符、命令回显）
5. 保存日志到 `log/` 目录
6. 返回结果

### 6. 处理结果

**成功**：
- 显示命令输出
- 提供日志文件路径
- 继续分析结果

**失败**：
- 显示错误信息
- 提供故障排查建议
- 询问是否重试（调整参数）

### 7. 记录历史

将命令追加到 `log/history.txt`：
```
2026-03-03 15:30:45 | /dev/ttyUSB0 | 115200 | cat /proc/version | SUCCESS
```

## 配置文件

### config.yaml（全局配置）

```yaml
default_baudrate: 115200
default_timeout: 5.0
default_prompt: '[#$>]'  # 正则表达式
common_baudrates:
  - 9600
  - 19200
  - 38400
  - 57600
  - 115200
  - 230400
  - 460800
  - 921600
favorite_ports:
  - /dev/ttyUSB0
  - /dev/ttyACM0
```

### devices/<device-name>.yaml（设备配置）

```yaml
name: X88Pro13
port: /dev/ttyUSB0
baudrate: 1500000
timeout: 10.0
prompt: 'buildroot login:|#'
description: Rockchip RK3528 TV Box running HAOS
```

## 日志格式

日志文件命名：`YYYY-MM-DD_HH-MM-SS_<port>.log`

日志内容：
```
=== Serial Terminal Log ===
Time: 2026-03-03 15:30:45
Port: /dev/ttyUSB0
Baudrate: 115200
Timeout: 5.0s
Command: cat /proc/version
---
[OUTPUT]
Linux version 6.12.0 (buildroot@buildroot) ...
---
[METADATA]
Duration: 1.23s
Exit: Success
Output Length: 156 bytes
```

## 故障排查

### 串口权限错误
```
错误: Permission denied: '/dev/ttyUSB0'
解决: sudo usermod -a -G dialout $USER
     然后重新登录
```

### 设备无响应
```
错误: Timeout waiting for prompt
可能原因:
  1. 波特率不匹配（尝试其他波特率）
  2. 设备未启动或挂起
  3. 提示符不匹配（检查设备提示符）
  4. 串口被其他程序占用
```

### 输出乱码
```
错误: 输出包含乱码字符
解决: 尝试其他波特率（常见: 115200, 1500000）
```

### pyserial 未安装
```
错误: No module named 'serial'
解决: pip install pyserial
     或: pip3 install pyserial
```

## 注意事项

- **用户确认**：每次执行命令前都需要用户确认，确保安全
- **日志记录**：所有操作都会记录到 log 目录，便于追溯
- **超时设置**：根据设备响应速度调整超时时间
- **提示符识别**：不同设备提示符不同，可能需要自定义
- **串口独占**：同一时间只能有一个程序访问串口
- **权限要求**：Linux 需要将用户添加到 dialout 组

## 高级用法

### 使用设备配置文件

如果已创建设备配置文件 `devices/x88pro13.yaml`：

```bash
/serial-terminal "cat /proc/version" --device x88pro13
```

### 批量执行命令

```bash
/serial-terminal "uname -a && cat /proc/cpuinfo && free -h"
```

### 自定义超时

```bash
/serial-terminal "dmesg" --timeout 10.0
```

## 参考资源

- **使用示例**：[examples.md](examples.md)
- **核心脚本**：[scripts/serial_exec.py](scripts/serial_exec.py)
- **串口列举**：[scripts/list_ports.py](scripts/list_ports.py)
- **配置文件**：[config.yaml](config.yaml)

---

**版本**: 1.0 | **维护者**: 建豪 (JianHao) | **创建**: 2026-03-03

---

**开始执行任务**：

根据提供的参数 `$ARGUMENTS`，按照上述步骤执行串口命令。
