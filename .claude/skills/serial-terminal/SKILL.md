---
name: serial-terminal
description: 通过宿主机串口与开发板（如 HAOS Rock 2A / X88Pro13 等）交互调试——执行命令、查看输出、诊断启动与硬件问题。当设备无法通过网络访问、或需要查看串口控制台/启动日志时使用。工具本体为 .github/scripts/serial/serial_tool.py。
---

# 串口终端调试（serial-terminal）

## 何时使用

- 需要通过串口控制台在开发板上执行命令（`dmesg`、`ha version`、`journalctl` 等）
- 查看设备启动日志、排查启动/硬件问题
- 网络（SSH/Web）不可用时的兜底调试手段

## 工具与前置

- **工具本体**：`.github/scripts/serial/serial_tool.py`（Python + pyserial）
- **依赖安装**：`pip install -r .github/scripts/requirements.txt`（所有脚本共用）
- **日志保存**：每次调用自动存到 `.github/scripts/serial/logs/`（已 gitignore）
- **串口权限**：需要当前用户属于 `dialout` 组（`sudo usermod -aG dialout $USER`）；权限不足时工具会提示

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

## 示例

```bash
# 探测 rock2a 是否就绪
python3 .github/scripts/serial/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --probe-only --prompt "# "

# 发送 Ctrl+C 中断卡住的程序（ha CLI spinner 等）
python3 .github/scripts/serial/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --keys ctrl-c --prompt "# " --timeout 10

# 多键 + 原始字节
python3 .github/scripts/serial/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --keys "ctrl-c,enter" --prompt "# " --timeout 10
python3 .github/scripts/serial/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --keys "\x03" --prompt "# " --timeout 10

# 查看内核日志尾部
python3 .github/scripts/serial/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --cmd "dmesg | tail -40" --prompt "# " --timeout 15

# 查看 HA 版本（若已在 root shell）
python3 .github/scripts/serial/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --cmd "ha version" --prompt "# " --timeout 20

# 登录后执行（首次连接可能出现 login:）
python3 .github/scripts/serial/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --login-user root --cmd "journalctl -b --no-pager | tail -60" --prompt "# " --timeout 30
```

## 配套工具

- **启动日志分析**：`.github/scripts/bootlog/analyze_bootlog.py` —— 解析本工具或 minicom 捕获的启动日志，输出结构化诊断报告（启动链、服务状态、错误分类）。
