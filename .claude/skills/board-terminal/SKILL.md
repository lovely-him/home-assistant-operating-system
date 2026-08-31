---
name: board-terminal
description: 通过宿主机串口或 SSH 与开发板（如 HAOS Rock 2A / X88Pro13 等）交互调试——执行命令、查看输出、诊断启动与硬件问题。串口用于网络不可用/查看启动日志；SSH 用于网络可达、需要退出码的场景。工具本体为 .github/scripts/board-terminal/serial_tool.py（串口）与 ssh_tool.py（SSH）。
---

# 板卡调试终端（board-terminal）

## 何时使用

- 需要通过串口控制台或 SSH 在开发板上执行命令（`dmesg`、`ha version`、`journalctl` 等）
- 查看设备启动日志、排查启动/硬件问题
- **通道选择**：
  - **串口**（`serial_tool.py`）：网络不可用、或需要串口控制台/启动日志时的兜底手段
  - **SSH**（`ssh_tool.py`）：网络可达时优先——命令可拿到退出码、无会话残留、输出更干净

## 工具与前置

- **工具本体**：`.github/scripts/board-terminal/`
  - `serial_tool.py`（Python + pyserial，串口）
  - `ssh_tool.py`（Python + 系统 ssh + sshpass，SSH）
  - `common.py`（两者共享：日志 / ANSI 清理 / 日志路径）
- **依赖安装**：
  - `pip install -r .github/scripts/requirements.txt`（pyserial，串口用）
  - `sudo apt install sshpass`（SSH 用，工具缺失时会提示）
- **日志保存**：每次调用自动存到 `.github/scripts/board-terminal/logs/`（已 gitignore）
- **串口权限**：需要当前用户属于 `dialout` 组（`sudo usermod -aG dialout $USER`）；权限不足时工具会提示

---

# 一、串口通道（serial_tool.py）

## 关键约定（AI 必须理解）

### 1. 端口与波特率：根据上下文推断
| 设备 | 常用串口 | 波特率 |
|------|---------|--------|
| HAOS Rock 2A（RK3528） | `/dev/ttyUSB0` | `1500000` |
| 其他 Rockchip 板 | `/dev/ttyUSB0`/`ttyACM0` | `1500000` 或 `115200` |

先 `ls /dev/ttyUSB* /dev/ttyACM*` 确认实际设备节点。

### 2. 提示符（prompt）：AI 根据上下文传入
工具用"提示符是否出现"判断终端是否处于可输入状态（probe 机制）：
- **root shell** → `--prompt "# "`（HAOS 串口登录后进入 root，提示符为 `# `）
- **HA CLI** → `--prompt "ha > "`（登录后输入 `ha` 进入的 CLI）
- **普通用户** → `--prompt "$ "`

不确定时先跑 `--probe-only`，让工具自动在常见提示符集中匹配，再根据回显判断。

### 3. 登录流程：HAOS 串口
HAOS 串口控制台可能出现 `homeassistant login:`：
- 用户名：`root`（无密码）
- 用 `--login-user root` 传入即可（密码留空）

### 4. 调用顺序建议（AI 调用时）
1. **先探测**：`serial_tool.py --probe-only --port ... --baud ... --prompt "# "`
   - `STATUS: READY` → 终端就绪，可以发命令
   - `STATUS: NOT_READY` → 检查接线/波特率/是否在登录页
2. **再执行命令**：`serial_tool.py --cmd "<命令>" --prompt "# " --timeout <秒>`
   - 工具会自动：探测 → 发命令 → 等待输出直到提示符重现 → 再探测
3. 每次调用都会在开头和结尾做 probe，确保不会因上一条命令停在特殊输入态（如 `vi`、`less`、交互式程序）而卡住后续命令。

### 5. 特殊输入态的恢复
如果 probe 返回 NOT_READY，可能终端停在交互程序里（如 `vi`、`less`、spinner 卡住）：
- 用 `--keys` 发送 Ctrl+C 中断：`--keys ctrl-c`（或原始字节 `--keys "\\x03"`），工具发送后会自动等待输出并探测提示符恢复
- 多键组合：`--keys "ctrl-c,enter"`；命名键支持 ctrl-a..ctrl-z、enter、tab、esc、space、backspace
- 仍不行则对设备断电重启后重新连接

### 串口示例

```bash
# 探测 rock2a 是否就绪
python3 .github/scripts/board-terminal/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --probe-only --prompt "# "

# 发送 Ctrl+C 中断卡住的程序（ha CLI spinner 等）
python3 .github/scripts/board-terminal/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --keys ctrl-c --prompt "# " --timeout 10

# 多键 + 原始字节
python3 .github/scripts/board-terminal/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --keys "ctrl-c,enter" --prompt "# " --timeout 10
python3 .github/scripts/board-terminal/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --keys "\x03" --prompt "# " --timeout 10

# 查看内核日志尾部
python3 .github/scripts/board-terminal/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --cmd "dmesg | tail -40" --prompt "# " --timeout 15

# 查看 HA 版本（若已在 root shell）
python3 .github/scripts/board-terminal/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --cmd "ha version" --prompt "# " --timeout 20

# 登录后执行（首次连接可能出现 login:）
python3 .github/scripts/board-terminal/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --login-user root --cmd "journalctl -b --no-pager | tail -60" --prompt "# " --timeout 30
```

---

# 二、SSH 通道（ssh_tool.py）

## 关键约定（AI 必须理解）

### 1. 目标与凭据：根据上下文推断
| 设备 | SSH 地址 | 用户名 |
|------|---------|--------|
| HAOS Rock 2A（示例） | `<设备 IP>` | `root` |

实际 IP/密码由上下文判断（或询问用户）；先 `--probe-only` 验证，密码仅在调用时传入，工具通过环境变量传递不会落盘。

### 2. 调用顺序建议（AI 调用时）
1. **先探测**：`ssh_tool.py --host <ip> --login-user root --login-pass <pass> --probe-only`
   - `STATUS: READY` → 连接可用，可以发命令
   - `STATUS: NOT_READY` → 检查 IP/用户名/密码/网络（错误详情会给出）
2. **再执行命令**：`ssh_tool.py --host <ip> --login-user root --login-pass <pass> --cmd "<命令>" --timeout <秒>`
   - `STATUS: OK (exit=0)` → 成功
   - `STATUS: FAILED (exit=N)` → 命令返回非零退出码
   - `STATUS: ERROR (超时 …)` → 命令超时

### 3. 与串口的差异（AI 必须理解）
- 每次命令是**独立进程**：`sshpass -e ssh user@host "<cmd>"`，无会话残留，不会卡死在 vi/less
- 命令返回**退出码**，工具直接给出 `OK/FAILED`
- **无需 prompt 探测**：探测 = 连接测试；`--keys` 不适用
- 密码经 `SSHPASS` 环境变量传给 `sshpass -e`，不进入进程列表/日志

### 4. 注意事项
- 需要 TTY 的交互命令（如 `ha` CLI）在非交互 SSH 下可能异常，改用非交互形式（如 `ha --raw-json` 等）
- `--login-pass` 留空时直接走系统 ssh（宿主机需已配置 SSH key 认证）
- 固定使用 `StrictHostKeyChecking=no`，首次连接不会卡确认

### SSH 示例

```bash
# 探测连接
python3 .github/scripts/board-terminal/ssh_tool.py --host 192.168.1.10 \
    --login-user root --login-pass xxx --probe-only

# 查看内核日志尾部
python3 .github/scripts/board-terminal/ssh_tool.py --host 192.168.1.10 \
    --login-user root --login-pass xxx --cmd "dmesg | tail -40" --timeout 15

# 查看 HA 版本
python3 .github/scripts/board-terminal/ssh_tool.py --host 192.168.1.10 \
    --login-user root --login-pass xxx --cmd "ha version" --timeout 20

# 查看本次启动日志（配合启动日志分析工具）
python3 .github/scripts/board-terminal/ssh_tool.py --host 192.168.1.10 \
    --login-user root --login-pass xxx --cmd "journalctl -b --no-pager | tail -200" --timeout 30

# 自定义 SSH 端口
python3 .github/scripts/board-terminal/ssh_tool.py --host 192.168.1.10 --ssh-port 2222 \
    --login-user root --login-pass xxx --cmd "ha version"
```

---

## 配套工具

- **启动日志分析**：`.github/scripts/bootlog/analyze_bootlog.py` —— 解析串口或 SSH 捕获的启动日志，输出结构化诊断报告（启动链、服务状态、错误分类）。

