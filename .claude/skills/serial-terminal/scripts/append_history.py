#!/usr/bin/env python3
"""
命令历史记录工具
"""

import sys
from datetime import datetime
from pathlib import Path


def append_history(log_dir: str, port: str, baudrate: int, command: str, success: bool):
    """
    追加命令到历史记录

    格式: YYYY-MM-DD HH:MM:SS | port | baudrate | command | status
    """
    try:
        # 确保日志目录存在
        log_path = Path(log_dir)
        log_path.mkdir(parents=True, exist_ok=True)

        # 历史文件路径
        history_file = log_path / 'history.txt'

        # 生成历史记录行
        timestamp = datetime.now().strftime('%Y-%m-%d %H:%M:%S')
        status = 'SUCCESS' if success else 'FAILED'
        history_line = f"{timestamp} | {port} | {baudrate} | {command} | {status}\n"

        # 追加到文件
        with open(history_file, 'a', encoding='utf-8') as f:
            f.write(history_line)

        return True
    except Exception as e:
        print(f"[WARNING] Failed to append history: {e}", file=sys.stderr)
        return False


if __name__ == '__main__':
    # 测试
    if len(sys.argv) < 6:
        print("Usage: append_history.py <log_dir> <port> <baudrate> <command> <success>")
        sys.exit(1)

    log_dir = sys.argv[1]
    port = sys.argv[2]
    baudrate = int(sys.argv[3])
    command = sys.argv[4]
    success = sys.argv[5].lower() in ['true', '1', 'success']

    if append_history(log_dir, port, baudrate, command, success):
        print("[INFO] History appended")
    else:
        print("[ERROR] Failed to append history")
        sys.exit(1)
