#!/usr/bin/env python3
"""ssh_tool.py - board-terminal 技能：AI 可调用的 SSH 远程执行工具

通过 SSH 与开发板交互（执行命令、查看输出、诊断问题），
专为 AI/脚本调用设计（一次性非交互命令模式）：

  - probe：执行 echo 测试，确认 SSH 连接可用
  - 执行命令：sshpass -e ssh user@host "<cmd>"，捕获输出与退出码
  - 输出自动保存到日志目录

用法:
    # 1) 仅测试连接
    python3 ssh_tool.py --host 192.168.1.10 --login-user root \
        --login-pass xxx --probe-only

    # 2) 执行单条命令
    python3 ssh_tool.py --host 192.168.1.10 --login-user root \
        --login-pass xxx --cmd "dmesg | tail -30" --timeout 15

    # 3) 自定义 SSH 端口
    python3 ssh_tool.py --host 192.168.1.10 --ssh-port 2222 \
        --login-user root --login-pass xxx --cmd "ha version"

依赖: 系统 ssh 客户端 + sshpass（sudo apt install sshpass）
密码通过 SSHPASS 环境变量传给 sshpass -e，不进入进程列表/日志；
--login-pass 留空时直接走系统 ssh（密钥认证）。

串口通道见同目录 serial_tool.py；共享组件见同目录 common.py。
"""

import argparse
import os
import shutil
import subprocess
import sys

from common import SessionLogger, clear_ansi, make_log_path

# SSH 固定选项（首次连接不卡确认、抑制 info 级提示、快速失败）
SSH_OPTS = [
    "-o", "StrictHostKeyChecking=no",
    "-o", "UserKnownHostsFile=/dev/null",
    "-o", "LogLevel=ERROR",
    "-o", "ConnectTimeout=5",
]

# 连接探测命令（退出码 0 即连接可用）
PROBE_CMD = "echo HASSOS_SSH_OK"


def check_sshpass():
    """检查 sshpass 是否可用，给出可操作提示。"""
    if shutil.which("sshpass") is None:
        print("错误: 缺少 sshpass。请先安装: sudo apt install sshpass",
              file=sys.stderr)
        return False
    return True


def build_cmd(args, command):
    """构造 ssh 命令。

    有密码: sshpass -e ssh <opts> user@host <cmd>（密码走 SSHPASS 环境变量）
    无密码: 直接 ssh <opts> user@host <cmd>（走密钥认证）
    """
    ssh = ["ssh"] + SSH_OPTS + ["-p", str(args.ssh_port),
                                f"{args.login_user}@{args.host}"]
    if command:
        ssh.append(command)
    if args.login_pass:
        return ["sshpass", "-e"] + ssh
    return ssh


def run_ssh(args, logger, command, tag="CMD"):
    """执行一次 SSH 命令，返回 (返回码, stdout文本, stderr文本)。

    返回码约定：0=成功；非0=命令失败；None=超时。
    """
    if args.login_pass:
        os.environ["SSHPASS"] = args.login_pass
    cmd = build_cmd(args, command)
    logger.log(tag, f"{args.login_user}@{args.host} {command!r}")
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True,
                              timeout=args.timeout)
        rc, out, err = proc.returncode, proc.stdout, proc.stderr
    except subprocess.TimeoutExpired as e:
        out, err = e.stdout or "", e.stderr or ""
        if isinstance(out, bytes):
            out = out.decode("utf-8", "replace")
        if isinstance(err, bytes):
            err = err.decode("utf-8", "replace")
        logger.log("ERR", f"timeout after {args.timeout}s")
        return None, out, err
    # 输出统一清理 ANSI 后打印/写日志（比串口原始输出更干净）
    if out:
        logger.rx(clear_ansi(out), tag="OUT")
    if err:
        logger.rx(clear_ansi(err), tag="ERR")
    return rc, out, err


def main():
    ap = argparse.ArgumentParser(
        description="AI 可调用的 SSH 远程执行工具（board-terminal 技能）",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="提示: 密码经 SSHPASS 环境变量传递，不进入进程列表")
    ap.add_argument("--host", required=True, help="SSH 目标地址（IP 或主机名）")
    ap.add_argument("--ssh-port", type=int, default=22, help="SSH 端口 (默认 22)")
    ap.add_argument("--login-user", required=True, help="SSH 登录用户名")
    ap.add_argument("--login-pass", default="",
                    help="SSH 登录密码（留空则走密钥认证）")
    ap.add_argument("--cmd", help="要执行的命令（不传则只做连接探测）")
    ap.add_argument("--probe-only", action="store_true",
                    help="只测试 SSH 连接，不执行命令")
    ap.add_argument("--timeout", type=float, default=10.0,
                    help="命令执行超时秒数")
    ap.add_argument("--log-dir", default=os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "logs"),
        help="日志保存目录")
    ap.add_argument("--quiet", action="store_true",
                    help="不打印原始输出（只看状态）")
    args = ap.parse_args()

    # ---- 1. 前置检查 ----
    if not check_sshpass():
        sys.exit(1)

    # ---- 2. 建立日志 ----
    log_path = make_log_path(args.log_dir, args.host, tag="ssh")
    logger = SessionLogger(log_path, args.quiet)

    status = 1
    try:
        # ---- 3. 连接探测 ----
        if not args.quiet:
            sys.stdout.write(f"== SSH 探测: {args.login_user}@{args.host} ==\n")
            sys.stdout.flush()
        rc, out, err = run_ssh(args, logger, PROBE_CMD, tag="PROBE")
        if rc != 0:
            if rc is None:
                detail = "连接超时"
            else:
                tail = (err or out or "").strip()
                detail = tail.splitlines()[-1] if tail else f"exit={rc}"
            logger.log("ERROR", f"SSH 探测失败: {detail}")
            print(f"\nSTATUS: NOT_READY (SSH 连接失败: {detail})",
                  file=sys.stderr, flush=True)
            status = 1
        elif args.probe_only or not args.cmd:
            print("\nSTATUS: READY", flush=True)
            status = 0
        else:
            # ---- 4. 执行命令 ----
            if not args.quiet:
                sys.stdout.write(f"\n== 执行命令: {args.cmd} ==\n")
                sys.stdout.flush()
            rc, out, err = run_ssh(args, logger, args.cmd, tag="CMD")
            if rc == 0:
                print("\nSTATUS: OK (exit=0)", flush=True)
                status = 0
            elif rc is None:
                print(f"\nSTATUS: ERROR (超时 {args.timeout}s)",
                      file=sys.stderr, flush=True)
                status = 1
            else:
                print(f"\nSTATUS: FAILED (exit={rc})", file=sys.stderr,
                      flush=True)
                status = 1

    except Exception as e:
        logger.log("ERROR", f"未预期异常: {type(e).__name__}: {e}")
        print(f"\nSTATUS: ERROR ({type(e).__name__}: {e})", file=sys.stderr,
              flush=True)
        status = 1
    finally:
        logger.close()

    if not args.quiet:
        print(f"\n== 日志已保存: {log_path} ==", flush=True)
    sys.exit(status)


if __name__ == "__main__":
    main()
