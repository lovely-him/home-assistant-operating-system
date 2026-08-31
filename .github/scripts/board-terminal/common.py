"""common.py - board-terminal 技能共享基础设施

serial_tool.py（串口）与 ssh_tool.py（SSH）共用的基础组件：
  - clear_ansi()     清理 ANSI 转义与控制字符
  - make_log_path()  生成带毫秒时间戳的日志路径
  - SessionLogger    会话日志（时间戳 + tag 行，实时打印 + 落盘）
"""

import datetime
import os
import re
import sys
import time

ANSI_RE = re.compile(r"\x1b\[[0-9;?]*[a-zA-Z]|\x1b\][^\x07]*\x07|\x1b[()][0-9A-B]")


def clear_ansi(data):
    """清理 ANSI 转义和大部分控制字符。"""
    return ANSI_RE.sub("", data)


def make_log_path(log_dir, ident, tag="session"):
    """生成带毫秒时间戳的日志路径，避免同秒多次运行互相覆盖。

    ident 用于区分目标（串口设备路径 / SSH 主机名），仅出现在文件名里。
    """
    os.makedirs(log_dir, exist_ok=True)
    now = datetime.datetime.now()
    ts = now.strftime("%Y%m%d-%H%M%S") + "-%03d" % (now.microsecond // 1000)
    name = str(ident).rsplit("/", 1)[-1].replace(":", "_")
    return os.path.join(log_dir, f"{tag}-{name}-{ts}.log")


class SessionLogger:
    """会话日志：边收边打印（非 quiet）并实时追加到日志文件。

    - rx()   : 数据行，既打印（非 quiet）也写日志（\\r 转义）
    - log()  : 元数据行（CMD/PROBE/LOGIN 等），只写日志
    - close(): 确保日志落盘
    """

    def __init__(self, log_path, quiet):
        self.quiet = quiet
        self.log_file = open(log_path, "a", encoding="utf-8")
        self._write("=== session start %s ===" %
                    datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"))

    def _write(self, line):
        self.log_file.write(f"[{time.strftime('%H:%M:%S')}] {line}\n")
        self.log_file.flush()

    def log(self, tag, text):
        """写入元数据行（仅日志，不打印）。"""
        safe = str(text).replace("\r", "\\r")
        for line in safe.split("\n"):
            self._write(f"{tag} {line}")

    def rx(self, text, tag="RX"):
        """写入数据行：实时打印 + 实时日志（\\r 转义）。"""
        safe = text.replace("\r", "\\r")
        for line in safe.split("\n"):
            self._write(f"{tag} {line}")
        if not self.quiet:
            sys.stdout.write(text)
            sys.stdout.flush()

    def close(self):
        if self.log_file is not None:
            self.log_file.flush()
            self.log_file.close()
            self.log_file = None
