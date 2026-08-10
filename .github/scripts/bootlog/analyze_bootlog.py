#!/usr/bin/env python3
"""analyze_bootlog.py - HAOS 串口启动日志分析工具

解析串口捕获的启动日志（如 minicom / serial_tool.py 捕获），输出结构化诊断报告：
  - 启动链各阶段（DDR / U-Boot SPL / BL31 / U-Boot / 内核 / systemd / 登录）
  - systemd 服务状态汇总 ([OK] / [FAILED])
  - 错误 / 警告分类（致命 / 非致命 / 预期）
  - 关键事件（分区挂载、网络、WiFi、外设）
  - 结论与问题提示

用法:
    python3 analyze_bootlog.py <启动日志文件> [--verbose]

纯 Python 标准库实现，无第三方依赖。
"""

import argparse
import os
import re
import sys
from collections import Counter, OrderedDict


# ---------------------------------------------------------------------------
# 正则模式
# ---------------------------------------------------------------------------
RE_SPL      = re.compile(r"U-Boot SPL (\S+)")
RE_BL31     = re.compile(r"BL31: v([\d.]+)")
RE_UBOOT    = re.compile(r"^U-Boot (?!SPL)(\d{4}\.\d+[^\s]*)", re.MULTILINE)
RE_KERNEL   = re.compile(r"Linux version (\S+)")
RE_MACHINE  = re.compile(r"Machine model: (.+)")
RE_SYSTEMD  = re.compile(r"systemd (\S+) running in system mode")
RE_HAOS_VER    = re.compile(r"Welcome to Home Assistant OS ([\d.]+)")
RE_HAOS_BANNER = re.compile(r"Welcome to Home Assistant(?: OS)?")
RE_LOGIN       = re.compile(r"(\S+) login:")
RE_OK       = re.compile(r"\[  OK  \] (.+)")
RE_FAILED   = re.compile(r"\[FAILED\] (.+)")

# 关键事件
RE_EROFS       = re.compile(r"erofs \(device (\S+)\): mounted")
RE_EXT4        = re.compile(r"EXT4-fs \((\S+)\): mounted")
RE_HAOS_MOUNT  = re.compile(r"Mounted HAOS (\w+) partition")
RE_GROW        = re.compile(r"Grow File System on (\S+)")
RE_END0        = re.compile(r"end0: renamed from eth0")
RE_PHY         = re.compile(r"PHY \[(\S+)\] driver \[(\S+)\]")
RE_WIFI_PROBE  = re.compile(r"aicwf_usb_probe vid:(\S+) pid:(\S+)")
RE_USB_DISCONN = re.compile(r"usb \S+: USB disconnect")
RE_PROBE_FAIL  = re.compile(r"probe with driver (\S+) failed with error (-\d+)")
RE_GPU         = re.compile(r"lima (\S+): (gp|pp\d+|l2_cache) -")
RE_GPT         = re.compile(r"GPT:.*header")
RE_DDR         = re.compile(r"DDR\s|LPDDR|change to: \d+MHz|DDR V")
RE_GROW        = re.compile(r"Grow File System on ([\w/]+)")

# 预期内的噪音（非问题）
EXPECTED_PATTERNS = [
    "bad CRC, import failed",          # U-Boot 首次启动环境变量
    "No OPTEE provided",               # 未使用 OP-TEE
    "opteed_fast",                     # 同上
    "GPT:",                            # 镜像写入大卡，备份头位置（data grow 处理）
    "F2FS-fs.*Magic Mismatch",         # 探测时尝试 F2FS 的正常输出
    "rdinit=/init failed",             # 内核 rdinit 检查
    "clk_ignore_unused",               # 命令行参数
    "-517",                            # EPROBE_DEFER，延迟探测（会重试）
    "System time before build time",   # 无 RTC 首次启动
    "MachineID '' is not valid",       # 首次启动
    "timezone change event source",    # 首次启动无时区文件
    "ramoops:",                        # pstore/ramoops 崩溃日志后端正常初始化（勿误判为 oops）
    "pstore: Registered ramoops",      # 同上
]


# ---------------------------------------------------------------------------
# 辅助函数
# ---------------------------------------------------------------------------
# ANSI 颜色/控制序列（systemd 彩色输出会把 [  OK  ]、目标名等拆开，解析前先剥离）
ANSI_RE = re.compile(r"\x1b\[[0-9;?]*[a-zA-Z]|\x1b\][^\x07]*\x07|\x1b[()][0-9A-B]")


def strip_ansi(text):
    """剥离 ANSI 颜色/控制序列，避免干扰文本匹配。"""
    return ANSI_RE.sub("", text)


def find_all(pattern, text, group=1):
    """返回所有匹配的捕获组。"""
    return pattern.findall(text)


def summarize(counter):
    """将 Counter 转为 '3x foo' 形式列表。"""
    return ", ".join(f"{v}x {k}" for k, v in counter.most_common())


def classify_line(line):
    """粗略分类一行属于哪个启动阶段。"""
    if re.search(r"U-Boot SPL", line):
        return "SPL"
    if re.search(r"BL31", line):
        return "BL31"
    if re.search(r"^U-Boot \d", line):
        return "U-Boot"
    if re.search(r"Booting Linux", line):
        return "内核启动"
    if re.search(r"systemd\[1\]|\[  OK  \]|\[FAILED\]", line):
        return "systemd"
    if re.search(r"login:", line):
        return "登录"
    return None


# ---------------------------------------------------------------------------
# 主分析
# ---------------------------------------------------------------------------
def analyze(path, verbose=False):
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        raw = f.read()

    # systemd 彩色输出含 ANSI 码（会把 [  OK  ]、Reached target 等拆开），先剥离
    raw = strip_ansi(raw)

    lines = raw.splitlines()
    total_lines = len(lines)

    # 阶段版本
    spl     = find_all(RE_SPL, raw)
    bl31    = find_all(RE_BL31, raw)
    uboot   = find_all(RE_UBOOT, raw)
    kernel  = find_all(RE_KERNEL, raw)
    machine = find_all(RE_MACHINE, raw)
    systemd = find_all(RE_SYSTEMD, raw)
    haos       = find_all(RE_HAOS_VER, raw)
    haos_banner = find_all(RE_HAOS_BANNER, raw)
    login   = find_all(RE_LOGIN, raw)

    # 服务状态
    ok_units     = RE_OK.findall(raw)
    failed_units = RE_FAILED.findall(raw)

    # 关键事件（所有值统一为字符串列表，便于格式化输出）
    events = OrderedDict()
    events["rootfs(erofs)"]      = find_all(RE_EROFS, raw)
    events["data(ext4)"]         = find_all(RE_EXT4, raw)
    events["HAOS分区挂载"]        = find_all(RE_HAOS_MOUNT, raw)
    events["data分区grow"]        = find_all(RE_GROW, raw)
    events["以太网end0"]          = find_all(RE_END0, raw)
    events["以太网PHY"]           = [f"{a}->{b}" for a, b in RE_PHY.findall(raw)]
    events["WiFi芯片检测"]        = [f"vid={a} pid={b}" for a, b in RE_WIFI_PROBE.findall(raw)]
    events["WiFi(USB断开)"]      = find_all(RE_USB_DISCONN, raw)
    events["驱动probe失败"]       = [f"{a} ({b})" for a, b in RE_PROBE_FAIL.findall(raw)]
    events["GPU(lima)"]          = [f"{a} {b}" for a, b in RE_GPU.findall(raw)]
    events["GPT备份头警告"]       = find_all(RE_GPT, raw)
    events["DDR初始化"]           = find_all(RE_DDR, raw)

    # 错误/警告收集
    err_lines = []
    warn_lines = []
    for line in lines:
        low = line.lower()
        is_expected = any(re.search(p, line) for p in EXPECTED_PATTERNS)
        if re.search(r"\b(failed|error|panic|oops)", low):
            if is_expected:
                continue
            err_lines.append(line.strip())
        elif "warn" in low or "caution" in low:
            if is_expected:
                continue
            warn_lines.append(line.strip())

    # 最终状态
    final_status = "未知"
    if "Reached target Multi-User System" in raw:
        final_status = "Multi-User System（启动完成）"
    elif "login:" in raw:
        final_status = "等待登录（启动基本完成）"
    elif "System Power Off" in raw or "Power down" in raw:
        final_status = "系统已关机/重启"
    elif "Kernel panic" in raw:
        final_status = "内核崩溃（Kernel panic）"
    else:
        final_status = "未捕获到完成标志（日志可能被截断）"

    # 致命问题判定（词边界避免 ramoops 内含 'oops' 误伤）
    re_fatal = re.compile(r"\b(?:panic|oops|segfault)\b|mount|probe with driver|no space")
    fatal = [l for l in err_lines if re_fatal.search(l.lower())]
    nonfatal = [l for l in err_lines if l not in fatal]

    # ---------------- 输出 ----------------
    print("=" * 60)
    print(f"HAOS 启动日志分析报告")
    print("=" * 60)
    print(f"文件      : {path}")
    print(f"总行数    : {total_lines} 行")
    print()
    print("── 启动链 ──────────────────────────────")
    print(f"  U-Boot SPL : {spl[0] if spl else '未检测到'}")
    print(f"  BL31       : v{bl31[0] if bl31 else '未检测到'}")
    print(f"  U-Boot     : {uboot[0] if uboot else '未检测到'}")
    print(f"  Linux 内核 : {kernel[0] if kernel else '未检测到'}")
    print(f"  板型       : {machine[0] if machine else '未检测到'}")
    print(f"  systemd    : {systemd[0] if systemd else '未检测到'}")
    if haos:
        print(f"  HAOS 版本  : {haos[0]}")
    elif haos_banner:
        print("  HAOS 版本  : 横幅存在（Welcome to Home Assistant），版本未随串口输出")
    else:
        print("  HAOS 版本  : 未检测到")
    print(f"  登录提示   : {login[0] if login else '未检测到'} (出现 login: 提示)")
    print(f"  最终状态   : {final_status}")
    print()
    print("── systemd 服务状态 ────────────────────")
    print(f"  成功([ OK ])  : {len(ok_units)} 个")
    print(f"  失败([FAILED]): {len(failed_units)} 个")
    if failed_units:
        for u in failed_units:
            print(f"    ✗ {u}")
    print()
    print("── 关键事件 ────────────────────────────")
    for name, vals in events.items():
        if vals:
            if name in ("WiFi(USB断开)", "驱动probe失败", "GPT备份头警告"):
                shown = summarize(Counter(vals))
            else:
                shown = ", ".join(vals[:3])
            print(f"  · {name}: {shown}")
    print()
    print("── 错误 / 警告 ─────────────────────────")
    if fatal:
        print(f"  🔴 致命问题 ({len(fatal)}):")
        for l in fatal[:10]:
            print(f"    {l[:120]}")
    else:
        print("  🔴 致命问题: 无")
    if nonfatal:
        print(f"  🟡 非致命 ({len(nonfatal)}):")
        for l in nonfatal[:10]:
            print(f"    {l[:120]}")
    if warn_lines:
        print(f"  🟠 警告 ({len(warn_lines)}):")
        for l in warn_lines[:5]:
            print(f"    {l[:120]}")
    print()
    print("── 结论 ────────────────────────────────")
    ok = "Multi-User" in final_status or "登录" in final_status
    print(f"  启动{'成功' if ok else '状态需人工确认'}：{final_status}")
    if failed_units:
        print(f"  有 {len(failed_units)} 个服务失败，多为网络/时间类非致命问题，需确认")
    if fatal:
        print(f"  存在 {len(fatal)} 个疑似致命问题，建议优先排查")
    print("=" * 60)

    if verbose:
        print()
        print("── 原始错误行（verbose）──────────────")
        for l in err_lines:
            print(f"  {l[:150]}")


def main():
    ap = argparse.ArgumentParser(description="HAOS 启动日志分析工具")
    ap.add_argument("logfile", help="启动日志文件路径")
    ap.add_argument("--verbose", action="store_true", help="输出更多原始错误行")
    args = ap.parse_args()

    if not os.path.isfile(args.logfile):
        print(f"错误: 找不到日志文件 {args.logfile}", file=sys.stderr)
        sys.exit(1)

    analyze(args.logfile, args.verbose)


if __name__ == "__main__":
    main()
