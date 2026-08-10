# serial-terminal 技能

通过宿主机串口与开发板交互调试的 AI 辅助技能。

## 组成

- **工具本体**：`.github/scripts/serial/serial_tool.py`（Python + pyserial，AI/脚本可调用）
- **启动日志分析**：`.github/scripts/bootlog/analyze_bootlog.py`
- **本技能**：`SKILL.md` 指导 AI 何时、如何调用工具

## 快速开始

```bash
# 安装依赖
pip install -r .github/scripts/requirements.txt

# 把当前用户加入 dialout 组（串口访问权限）
sudo usermod -aG dialout $USER
newgrp dialout

# 探测串口
python3 .github/scripts/serial/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 --probe-only

# 执行命令
python3 .github/scripts/serial/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --cmd "dmesg | tail -40" --prompt "# " --timeout 15
```

## 详细说明

见 `SKILL.md`。
