# Serial Terminal 使用示例

## 基本用法

### 1. 查询设备信息

**场景**：查看设备的内核版本

```bash
/serial-terminal "cat /proc/version"
```

**执行流程**：
1. 列出可用串口
2. 如果有多个串口，让用户选择
3. 确认命令执行
4. 执行并返回结果
5. 保存日志到 `log/2026-03-03_15-30-45_ttyUSB0.log`

**输出示例**：
```
Linux version 6.12.0 (buildroot@buildroot) (gcc version 13.2.0) #1 SMP Mon Mar 3 10:00:00 UTC 2026
```

### 2. 指定串口和波特率

**场景**：使用特定的串口配置

```bash
/serial-terminal "uname -a" --port /dev/ttyUSB0 --baudrate 115200
```

### 3. 使用设备配置文件

**场景**：使用预定义的设备配置（X88Pro13）

```bash
/serial-terminal "cat /proc/cpuinfo" --device x88pro13
```

**优势**：
- 自动使用正确的波特率（1500000）
- 自动使用正确的提示符
- 自动使用正确的超时时间

### 4. 批量执行命令

**场景**：一次执行多个命令

```bash
/serial-terminal "uname -a && cat /proc/cpuinfo && free -h"
```

### 5. 查看设备日志

**场景**：查看最近的内核日志

```bash
/serial-terminal "dmesg | tail -n 50"
```

### 6. 自定义超时时间

**场景**：执行耗时较长的命令

```bash
/serial-terminal "find / -name '*.log'" --timeout 30.0
```

## 典型工作流程

### 场景 1：调试设备启动问题

**AI 分析流程**：

1. **查看内核版本**
   ```bash
   /serial-terminal "cat /proc/version"
   ```

2. **检查启动日志**
   ```bash
   /serial-terminal "dmesg | grep -i error"
   ```

3. **查看系统服务状态**
   ```bash
   /serial-terminal "systemctl status"
   ```

4. **检查磁盘空间**
   ```bash
   /serial-terminal "df -h"
   ```

5. **AI 分析日志并给出建议**

### 场景 2：检查硬件配置

**AI 分析流程**：

1. **查看 CPU 信息**
   ```bash
   /serial-terminal "cat /proc/cpuinfo"
   ```

2. **查看内存信息**
   ```bash
   /serial-terminal "free -h && cat /proc/meminfo"
   ```

3. **查看存储设备**
   ```bash
   /serial-terminal "lsblk && cat /proc/partitions"
   ```

4. **AI 生成硬件配置报告**

### 场景 3：排查网络问题

**AI 分析流程**：

1. **检查网络接口**
   ```bash
   /serial-terminal "ip addr show"
   ```

2. **检查路由表**
   ```bash
   /serial-terminal "ip route show"
   ```

3. **测试网络连接**
   ```bash
   /serial-terminal "ping -c 4 8.8.8.8"
   ```

4. **查看网络日志**
   ```bash
   /serial-terminal "dmesg | grep -i eth"
   ```

5. **AI 诊断网络问题并给出解决方案**

## 高级用法

### 1. 处理登录提示

**场景**：设备需要登录

如果设备显示 `buildroot login:`，需要先发送登录命令：

```bash
/serial-terminal "root" --prompt "Password:|#"
```

然后执行实际命令：

```bash
/serial-terminal "cat /proc/version"
```

**更好的方案**：在设备配置文件中设置自动登录脚本

### 2. 处理交互式命令

**场景**：命令需要用户输入

对于需要交互的命令（如 `vi`, `top`），建议使用非交互模式：

```bash
# 不推荐
/serial-terminal "top"  # 会挂起

# 推荐
/serial-terminal "top -b -n 1"  # 批处理模式，执行一次
```

### 3. 处理长输出

**场景**：命令输出很长

```bash
# 限制输出行数
/serial-terminal "dmesg | tail -n 100"

# 或者使用 grep 过滤
/serial-terminal "dmesg | grep -i 'error\|warn'"
```

### 4. 处理特殊字符

**场景**：命令包含特殊字符

```bash
# 使用单引号包裹命令
/serial-terminal 'echo "Hello World" > /tmp/test.txt'

# 或者转义特殊字符
/serial-terminal "cat /proc/cmdline | grep -o 'root=[^ ]*'"
```

## 故障排查示例

### 问题 1：串口权限错误

**错误信息**：
```
[ERROR] Serial port error: [Errno 13] Permission denied: '/dev/ttyUSB0'
```

**解决方案**：
```bash
# 将用户添加到 dialout 组
sudo usermod -a -G dialout $USER

# 重新登录或使用 newgrp
newgrp dialout

# 验证权限
ls -l /dev/ttyUSB0
```

### 问题 2：设备无响应

**错误信息**：
```
[WARNING] Timeout waiting for prompt (waited 5.0s)
```

**可能原因和解决方案**：

1. **波特率不匹配**
   ```bash
   # 尝试其他波特率
   /serial-terminal "cat /proc/version" --baudrate 1500000
   ```

2. **设备未启动**
   - 检查设备电源
   - 检查串口连接

3. **提示符不匹配**
   ```bash
   # 使用更宽松的提示符匹配
   /serial-terminal "cat /proc/version" --prompt "."
   ```

4. **串口被占用**
   ```bash
   # 检查是否有其他程序占用串口
   lsof /dev/ttyUSB0
   ```

### 问题 3：输出乱码

**错误信息**：
```
[RESULT]
�����������
```

**解决方案**：
```bash
# 尝试常见波特率
/serial-terminal "cat /proc/version" --baudrate 115200
/serial-terminal "cat /proc/version" --baudrate 1500000
/serial-terminal "cat /proc/version" --baudrate 921600
```

### 问题 4：pyserial 未安装

**错误信息**：
```
[ERROR] pyserial not installed. Please run: pip install pyserial
```

**解决方案**：
```bash
# 使用 pip 安装
pip install pyserial

# 或使用 pip3
pip3 install pyserial

# 或使用系统包管理器
sudo apt install python3-serial  # Debian/Ubuntu
sudo yum install python3-pyserial  # CentOS/RHEL
```

## 日志分析

### 查看日志文件

```bash
# 查看最新的日志
ls -lt .claude/skills/serial-terminal/log/ | head -n 5

# 查看特定日志
cat .claude/skills/serial-terminal/log/2026-03-03_15-30-45_ttyUSB0.log
```

### 日志文件结构

```
=== Serial Terminal Log ===
Time: 2026-03-03 15:30:45
Port: /dev/ttyUSB0
Baudrate: 115200
Timeout: 5.0s
Command: cat /proc/version
---
[OUTPUT]
Linux version 6.12.0 ...
---
[RAW OUTPUT]
^[[0m^[[1mLinux version 6.12.0 ...^[[0m
---
[METADATA]
Duration: 1.23s
Exit: Success
Output Length: 156 bytes
Raw Output Length: 178 bytes
```

### 命令历史

```bash
# 查看命令历史
cat .claude/skills/serial-terminal/log/history.txt

# 示例输出
2026-03-03 15:30:45 | /dev/ttyUSB0 | 115200 | cat /proc/version | SUCCESS
2026-03-03 15:31:20 | /dev/ttyUSB0 | 115200 | free -h | SUCCESS
2026-03-03 15:32:10 | /dev/ttyUSB0 | 115200 | dmesg | FAILED
```

## 最佳实践

### 1. 使用设备配置文件

为常用设备创建配置文件，避免每次都指定参数：

```yaml
# devices/my-device.yaml
name: MyDevice
port: /dev/ttyUSB0
baudrate: 115200
timeout: 5.0
prompt: '[#$>]'
```

### 2. 命令简洁明确

避免使用交互式命令，优先使用批处理模式：

```bash
# 好
/serial-terminal "ps aux | head -n 20"

# 不好
/serial-terminal "top"  # 会挂起
```

### 3. 合理设置超时

根据命令的预期执行时间设置超时：

```bash
# 快速命令
/serial-terminal "uname -a" --timeout 3.0

# 慢速命令
/serial-terminal "find / -name '*.log'" --timeout 30.0
```

### 4. 定期清理日志

```bash
# 删除 30 天前的日志
find .claude/skills/serial-terminal/log/ -name "*.log" -mtime +30 -delete
```

### 5. 保存重要配置

将设备配置文件提交到 git，方便团队共享：

```bash
git add .claude/skills/serial-terminal/devices/
git commit -m "Add device configurations"
```

## 参考命令速查

### 系统信息
```bash
uname -a                    # 系统信息
cat /proc/version           # 内核版本
cat /proc/cpuinfo           # CPU 信息
cat /proc/meminfo           # 内存信息
```

### 资源监控
```bash
free -h                     # 内存使用
df -h                       # 磁盘使用
top -b -n 1                 # 进程列表（批处理模式）
ps aux                      # 进程列表
```

### 日志查看
```bash
dmesg                       # 内核日志
dmesg | tail -n 50          # 最近 50 行内核日志
dmesg | grep -i error       # 错误日志
journalctl -n 50            # systemd 日志（最近 50 行）
```

### 网络诊断
```bash
ip addr show                # 网络接口
ip route show               # 路由表
ping -c 4 8.8.8.8          # 测试网络连接
netstat -tuln               # 监听端口
```

### 存储信息
```bash
lsblk                       # 块设备列表
cat /proc/partitions        # 分区信息
mount                       # 挂载点
```

### Home Assistant OS 特定
```bash
ha info                     # HA 信息
ha os info                  # OS 信息
ha supervisor info          # Supervisor 信息
ha core info                # Core 信息
```

---

**提示**：所有命令执行前都会要求用户确认，确保安全。日志文件保存在 `log/` 目录，便于追溯和分析。
