# board-terminal 技能

通过宿主机串口或 SSH 与开发板交互调试的 AI 辅助技能。

## 组成

- **串口工具**：`.github/scripts/board-terminal/serial_tool.py`（Python + pyserial，AI/脚本可调用）
- **SSH 工具**：`.github/scripts/board-terminal/ssh_tool.py`（Python + 系统 ssh + sshpass）
- **共享组件**：`.github/scripts/board-terminal/common.py`（日志 / ANSI 清理 / 日志路径）
- **启动日志分析**：`.github/scripts/bootlog/analyze_bootlog.py`
- **本技能**：`SKILL.md` 指导 AI 何时、如何调用工具

## 快速开始

```bash
# 安装依赖
pip install -r .github/scripts/requirements.txt

# 串口访问权限（dialout 组）
sudo usermod -aG dialout $USER
newgrp dialout

# SSH 密码认证依赖
sudo apt install sshpass

# 串口：探测
python3 .github/scripts/board-terminal/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 --probe-only

# 串口：执行命令
python3 .github/scripts/board-terminal/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --cmd "dmesg | tail -40" --prompt "# " --timeout 15

# SSH：探测
python3 .github/scripts/board-terminal/ssh_tool.py --host <ip> --login-user root \
    --login-pass <pass> --probe-only

# SSH：执行命令
python3 .github/scripts/board-terminal/ssh_tool.py --host <ip> --login-user root \
    --login-pass <pass> --cmd "dmesg | tail -40" --timeout 15
```

## 详细说明

见 `SKILL.md`。
