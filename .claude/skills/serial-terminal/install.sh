#!/bin/bash
# Serial Terminal Skill 安装脚本

echo "=== Serial Terminal Skill 安装 ==="
echo ""

# 检查 Python
echo "[1/3] 检查 Python 环境..."
if command -v python3 &> /dev/null; then
    PYTHON_VERSION=$(python3 --version)
    echo "✓ Python 已安装: $PYTHON_VERSION"
else
    echo "✗ Python 未安装，请先安装 Python 3"
    exit 1
fi

# 安装 pyserial
echo ""
echo "[2/3] 安装 pyserial 库..."
if python3 -c "import serial" 2>/dev/null; then
    SERIAL_VERSION=$(python3 -c "import serial; print(serial.__version__)")
    echo "✓ pyserial 已安装: $SERIAL_VERSION"
else
    echo "正在安装 pyserial..."
    pip3 install pyserial
    if [ $? -eq 0 ]; then
        echo "✓ pyserial 安装成功"
    else
        echo "✗ pyserial 安装失败，请手动运行: pip3 install pyserial"
        exit 1
    fi
fi

# 检查串口权限
echo ""
echo "[3/3] 检查串口权限..."
if groups | grep -q dialout; then
    echo "✓ 用户已在 dialout 组"
else
    echo "⚠ 用户不在 dialout 组，可能无法访问串口"
    echo "  运行以下命令添加权限（需要重新登录）："
    echo "  sudo usermod -a -G dialout $USER"
fi

# 测试串口列举
echo ""
echo "=== 测试串口列举 ==="
python3 scripts/list_ports.py

echo ""
echo "=== 安装完成 ==="
echo "使用方法: /serial-terminal \"your-command\""
echo "详细文档: 查看 SKILL.md 和 examples.md"
