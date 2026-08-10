# .github/scripts 工具脚本索引

按功能模块划分的子目录，**所有脚本共用根目录的 `requirements.txt`** 一份依赖。

## 目录结构

```
scripts/
├── requirements.txt        # 所有脚本共用的 Python 依赖
├── README.md               # 本索引
├── serial/                 # 串口交互调试
│   ├── serial_tool.py      # 通过串口与开发板交互（发命令/按键/登录），AI 可调用
│   └── logs/               # serial_tool 自动保存的会话日志（已 gitignore）
└── bootlog/                # 启动日志分析
    └── analyze_bootlog.py  # 解析串口/启动日志，输出结构化诊断报告
```

## 使用

```bash
# 安装依赖（一次安装，全部脚本共用）
pip install -r .github/scripts/requirements.txt

# 串口交互（探测/发命令/发按键）
python3 .github/scripts/serial/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 --probe-only
python3 .github/scripts/serial/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --cmd "dmesg | tail -40" --prompt "# " --timeout 15
python3 .github/scripts/serial/serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
    --keys ctrl-c --prompt "# "

# 启动日志分析
python3 .github/scripts/bootlog/analyze_bootlog.py <日志文件> [--verbose]
```

## 约定

- 新增功能脚本时，在 `scripts/` 下**新建对应功能子目录**（如 `serial/`、`bootlog/`），不要直接堆在根目录。
- 新脚本的依赖统一追加到根 `requirements.txt`，各子目录不单独维护依赖文件。
- 需要 AI 引导的功能脚本，可在 `.claude/skills/` 下建对应技能，并在技能文档中引用本目录脚本。
