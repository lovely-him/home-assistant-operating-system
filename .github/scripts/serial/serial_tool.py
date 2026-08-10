#!/usr/bin/env python3
"""serial_tool.py - AI 可调用的串口交互工具

通过串口终端与开发板交互（执行命令、查看输出、诊断启动问题），
专为 AI/脚本调用设计（纯单命令模式）：

  - probe：发送回车，检测提示符，确认终端处于"可输入状态"
    （避免上一条命令停留在特殊输入态导致后续命令错乱）
  - 执行命令：发送命令并等待输出（直到提示符再次出现或超时）
  - 可选登录流程（用户名/密码，均可为空）
  - 收发内容自动保存到日志目录

用法:
    # 1) 仅探测终端状态（AI 先确认设备/提示符）
    python3 serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
        --probe-only --prompt "# "

    # 2) 执行单条命令（自动: 探测 -> 发命令 -> 再探测）
    python3 serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
        --cmd "ha version" --prompt "# " --timeout 15

    # 3) 带登录（HAOS 串口: homeassistant login: 输入 root，无密码）
    python3 serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
        --login-user root --cmd "dmesg | tail -30" --prompt "# "

    # 4) 发送按键/控制序列（如中断卡住的程序）
    python3 serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
        --keys ctrl-c --prompt "# "
    python3 serial_tool.py --port /dev/ttyUSB0 --baud 1500000 \
        --keys "ctrl-c,enter" --prompt "# "
    #    命名键: ctrl-a..ctrl-z, enter/return, tab, space, esc/escape, backspace/del
    #    原始字节: \\x03 等 \\xHH；多键用逗号分隔；普通字符直接发送

依赖: pip install pyserial    (见 requirements.txt)

提示符(prompt)由 AI 根据上下文传入:
  - root shell  : "# "
  - 普通用户    : "$ "
  - HA CLI      : "ha > "
  未指定时自动在常见提示符集中匹配。
"""

import argparse
import datetime
import os
import re
import sys
import time

try:
    import serial
except ImportError:
    print("错误: 缺少 pyserial 依赖。请先安装: pip install pyserial",
          file=sys.stderr)
    sys.exit(2)

# 默认提示符集（--prompt 未指定时使用）
DEFAULT_PROMPTS = ["# ", "$ ", "> ", "ha > ", "login: "]

# 终端控制字符（用于清理回显中的颜色/光标控制）
ANSI_RE = re.compile(r"\x1b\[[0-9;?]*[a-zA-Z]|\x1b\][^\x07]*\x07|\x1b[()][0-9A-B]")
CTRL_RE = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")


def clear_ansi(data):
    """清理 ANSI 转义和大部分控制字符。"""
    return ANSI_RE.sub("", data)


def detect_prompt(data, prompts):
    """检测 data 中最后出现的提示符，返回该提示符；未命中返回 None。

    提示符通常出现在"行尾"，取所有命中里位置最靠后的一个。
    """
    clean = clear_ansi(data)
    best = None
    for p in prompts:
        idx = clean.rfind(p)
        if idx != -1:
            if best is None or idx > best[1]:
                best = (p, idx)
    return best[0] if best else None


def read_available(ser, logger, duration, tag="RX", quiet_period=0.05):
    """读取到达的串口数据；边收边打印（flush）+ 实时写日志。

    改进：不再死等满 duration。有数据就读并刷新"活跃时间"；
    连续 quiet_period 秒无新数据即提前返回。duration 仅作整体超时上限。
    """
    end = time.time() + duration
    chunks = []
    last_active = time.time()
    while time.time() < end:
        n = ser.in_waiting
        if n:
            data = ser.read(n)
            chunks.append(data)
            logger.rx(data.decode("utf-8", "replace"), tag=tag)
            last_active = time.time()
        elif time.time() - last_active >= quiet_period:
            break
        else:
            time.sleep(0.01)
    return b"".join(chunks)


def read_until_prompt(ser, logger, prompts, timeout, settle=0.15, tag="OUT"):
    """持续读取直到出现提示符或超时；边收边打印/写日志。

    返回 (累积文本, 是否命中提示符)。
    """
    end = time.time() + timeout
    buf = b""
    while time.time() < end:
        n = ser.in_waiting
        if n:
            data = ser.read(n)
            buf += data
            logger.rx(data.decode("utf-8", "replace"), tag=tag)
            if detect_prompt(buf.decode("utf-8", "replace"), prompts):
                # 提示符出现后稍等吸收残余（残余同样实时输出）
                settle_end = time.time() + settle
                while time.time() < settle_end:
                    m = ser.in_waiting
                    if m:
                        data = ser.read(m)
                        buf += data
                        logger.rx(data.decode("utf-8", "replace"), tag=tag)
                    else:
                        time.sleep(0.01)
                return buf.decode("utf-8", "replace"), True
        else:
            time.sleep(0.01)
    # 超时后吸收最后一点输出
    tail_end = time.time() + 0.15
    while time.time() < tail_end:
        m = ser.in_waiting
        if m:
            data = ser.read(m)
            buf += data
            logger.rx(data.decode("utf-8", "replace"), tag=tag)
        else:
            time.sleep(0.01)
    return buf.decode("utf-8", "replace"), False


# 命名按键 -> 发送字节（用于 --keys 参数）
NAMED_KEYS = {
    f"ctrl-{chr(c)}": chr(c - 96) for c in range(ord("a"), ord("z") + 1)
}
NAMED_KEYS.update({
    "enter": "\r", "return": "\r",
    "tab": "\t", "space": " ",
    "esc": "\x1b", "escape": "\x1b",
    "backspace": "\x7f", "del": "\x7f", "delete": "\x7f",
})


def parse_keys(keys):
    """把 --keys 参数解析为要发送的字节串。

    支持：
      - 命名键：ctrl-a..ctrl-z、enter/return、tab、space、esc/escape、backspace/del
      - 原始字节：\\xHH（如 \\x03 表示 Ctrl+C）
      - 常见转义：\\n、\\r、\\t
      - 多键：逗号分隔（如 "ctrl-c,enter"）；普通字符直接按 UTF-8 发送
    """
    out = b""
    for part in keys.split(","):
        part = part.strip()
        if not part:
            continue
        low = part.lower()
        if low in NAMED_KEYS:
            out += NAMED_KEYS[low].encode()
        elif re.fullmatch(r"\\x[0-9a-fA-F]{2}", part):
            out += bytes([int(part[2:], 16)])
        elif part == r"\n":
            out += b"\n"
        elif part == r"\r":
            out += b"\r"
        elif part == r"\t":
            out += b"\t"
        else:
            out += part.encode("utf-8")
    return out


def probe(ser, logger, prompts, settle=0.15, timeout=2.0, tag="PROBE"):
    """发送回车，检测提示符，判断终端是否可输入；回显实时输出。

    返回 (命中提示符, 回显文本)。
    """
    ser.reset_input_buffer()
    ser.write(b"\r")
    data = read_available(ser, logger, timeout, tag=tag)
    text = data.decode("utf-8", "replace")
    prompt = detect_prompt(text, prompts)
    if prompt is None:
        # 长命令/登录页可能回显慢，重试一次
        time.sleep(settle)
        data += read_available(ser, logger, timeout, tag=tag)
        text = data.decode("utf-8", "replace")
        prompt = detect_prompt(text, prompts)
    return prompt, text


def check_access(port):
    """检查串口设备存在性与访问权限，给出可操作提示。"""
    if not os.path.exists(port):
        print(f"错误: 串口设备 {port} 不存在", file=sys.stderr)
        print("  提示: 检查 USB-TTL 是否连接；可用 ls /dev/ttyUSB* /dev/ttyACM* 查看",
              file=sys.stderr)
        return False
    if not os.access(port, os.R_OK | os.W_OK):
        print(f"错误: 无权限访问 {port}", file=sys.stderr)
        print("  提示: 将当前用户加入 dialout 组:", file=sys.stderr)
        print("        sudo usermod -aG dialout $USER", file=sys.stderr)
        print("        然后重新登录或执行 newgrp dialout", file=sys.stderr)
        return False
    return True


def make_log_path(log_dir, port, tag="serial"):
    """生成带毫秒时间戳的日志路径，避免同秒多次运行互相覆盖。"""
    os.makedirs(log_dir, exist_ok=True)
    now = datetime.datetime.now()
    ts = now.strftime("%Y%m%d-%H%M%S") + "-%03d" % (now.microsecond // 1000)
    return os.path.join(log_dir, f"{tag}-{ts}.log")


class SerialLogger:
    """实时输出管理：串口数据边收边打印（flush），并实时追加到日志文件。

    - rx()   : 串口原始数据，既打印（非 quiet）也写日志（\r 转义）
    - log()  : 元数据行（PROBE/CMD/LOGIN 等），只写日志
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
        """写入串口原始数据：实时打印 + 实时日志（\r 转义）。"""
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


def main():
    ap = argparse.ArgumentParser(
        description="AI 可调用的串口交互工具",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="提示符(prompt)建议由调用者根据上下文传入（# / $ / ha >）")
    ap.add_argument("--port", default="/dev/ttyUSB0", help="串口设备 (默认 /dev/ttyUSB0)")
    ap.add_argument("--baud", type=int, default=1500000, help="波特率 (默认 1500000)")
    ap.add_argument("--cmd", help="要执行的命令（不传则只做探测）")
    ap.add_argument("--keys", help="发送按键/控制序列（不追加回车）。"
                    "命名键如 ctrl-c/ctrl-d/enter/tab/escape/space；"
                    "原始字节如 \\x03；多键逗号分隔如 ctrl-c,enter")
    ap.add_argument("--probe-only", action="store_true", help="只探测终端状态，不发命令")
    ap.add_argument("--prompt", help="提示符（如 '# ', '$ ', 'ha > '），未指定则自动匹配")
    ap.add_argument("--login-user", help="登录用户名（可为空）")
    ap.add_argument("--login-pass", default="", help="登录密码（可为空）")
    ap.add_argument("--timeout", type=float, default=10.0, help="命令输出等待秒数")
    ap.add_argument("--log-dir", default=os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "logs"),
        help="日志保存目录")
    ap.add_argument("--quiet", action="store_true", help="不打印原始输出（只看状态）")
    args = ap.parse_args()

    # ---- 1. 权限检查 ----
    if not check_access(args.port):
        sys.exit(1)

    prompts = [args.prompt] if args.prompt else DEFAULT_PROMPTS

    # ---- 2. 打开串口 ----
    try:
        ser = serial.Serial(args.port, args.baud, timeout=1)
    except serial.SerialException as e:
        print(f"错误: 打开串口失败: {e}", file=sys.stderr)
        sys.exit(1)

    # 串口成功打开后再建立实时日志（边收边写，异常也不丢）
    log_path = make_log_path(args.log_dir, args.port)
    logger = SerialLogger(log_path, args.quiet)

    status = 1
    try:
        time.sleep(0.05)

        # ---- 3. 初始探测 ----
        if not args.quiet:
            sys.stdout.write("== 初始探测 ==\n")
            sys.stdout.flush()
        prompt, echo = probe(ser, logger, prompts)

        # ---- 4. 登录流程（如需要）----
        # 出现 login: 或指定了 --login-user 且尚未就绪 -> 尝试登录
        if args.login_user or "login:" in echo:
            if not args.quiet:
                sys.stdout.write("\n== 登录流程 ==\n")
                sys.stdout.flush()
            if args.login_user:
                ser.write((args.login_user + "\r").encode())
                logger.log("LOGIN", f"user={args.login_user!r}")
                time.sleep(0.8)
                read_available(ser, logger, 1.0, tag="LOGIN")
                if args.login_pass:
                    ser.write((args.login_pass + "\r").encode())
                    logger.log("LOGIN", "password sent")
                    time.sleep(0.8)
                    read_available(ser, logger, 1.0, tag="LOGIN")
                time.sleep(0.5)
            # 登录后再次探测
            prompt, echo2 = probe(ser, logger, prompts, tag="PROBE-after-login")

        # ---- 5. 发送按键/控制序列（如提供）----
        if args.keys:
            if not args.quiet:
                sys.stdout.write(f"\n== 发送按键: {args.keys} ==\n")
                sys.stdout.flush()
            ser.reset_input_buffer()
            payload = parse_keys(args.keys)
            ser.write(payload)
            logger.log("KEYS", f"keys={args.keys!r} payload={payload!r}")
            out, got_prompt = read_until_prompt(ser, logger, prompts, args.timeout)
            if not args.quiet:
                sys.stdout.write(f"\n== 按键结束 (prompt匹配={got_prompt}) ==\n")
                sys.stdout.flush()

        # ---- 6. 执行命令（如提供）----
        if args.cmd:
            if not args.quiet:
                sys.stdout.write(f"\n== 执行命令: {args.cmd} ==\n")
                sys.stdout.flush()
            ser.reset_input_buffer()
            ser.write((args.cmd + "\r").encode())
            logger.log("CMD", args.cmd)
            out, got_prompt = read_until_prompt(ser, logger, prompts, args.timeout)
            if not args.quiet:
                sys.stdout.write(f"\n== 命令结束 (prompt匹配={got_prompt}) ==\n")
                sys.stdout.flush()

        # ---- 7. 结束探测 ----
        if not args.quiet:
            sys.stdout.write("\n== 结束探测 ==\n")
            sys.stdout.flush()
        prompt_end, echo_end = probe(ser, logger, prompts, tag="PROBE-end")

        # ---- 8. 状态判定 ----
        ready = prompt is not None and prompt_end is not None
        if ready:
            print(f"\nSTATUS: READY (提示符: {prompt_end!r})", flush=True)
            status = 0
        else:
            print("\nSTATUS: NOT_READY (未检测到提示符，请检查端口/波特率/接线)",
                  flush=True)
            status = 1

    except KeyboardInterrupt:
        logger.log("ABORT", "KeyboardInterrupt (Ctrl+C)")
        print("\nSTATUS: ABORTED (用户中断)", file=sys.stderr, flush=True)
        status = 130
    except serial.SerialException as e:
        logger.log("ERROR", f"串口异常: {e}")
        print(f"\nSTATUS: ERROR (串口异常: {e})", file=sys.stderr, flush=True)
        status = 1
    except Exception as e:
        logger.log("ERROR", f"未预期异常: {type(e).__name__}: {e}")
        print(f"\nSTATUS: ERROR ({type(e).__name__}: {e})", file=sys.stderr,
              flush=True)
        status = 1

    finally:
        # 无论正常还是异常，都确保串口关闭、日志落盘
        ser.close()
        logger.close()

    if not args.quiet:
        print(f"\n== 日志已保存: {log_path} ==", flush=True)
    sys.exit(status)


if __name__ == "__main__":
    main()
