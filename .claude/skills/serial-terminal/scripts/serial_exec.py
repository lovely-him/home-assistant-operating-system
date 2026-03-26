#!/usr/bin/env python3
"""
Serial Terminal Executor
执行串口命令并记录日志
"""

import argparse
import re
import sys
import time
from datetime import datetime
from pathlib import Path

try:
    import serial
except ImportError:
    print("[ERROR] pyserial not installed. Please run: pip install pyserial", file=sys.stderr)
    sys.exit(1)

try:
    import yaml
except ImportError:
    print("[ERROR] PyYAML not installed. Please run: pip install pyyaml", file=sys.stderr)
    sys.exit(1)


SCRIPT_DIR = Path(__file__).resolve().parent
SKILL_DIR = SCRIPT_DIR.parent
DEFAULT_CONFIG_FILE = SKILL_DIR / 'config.yaml'
DEFAULT_DEVICES_DIR = SKILL_DIR / 'devices'


def load_yaml_file(path: Path) -> dict:
    """加载 YAML 配置文件，不存在时返回空字典。"""
    if not path.exists():
        return {}

    with open(path, 'r', encoding='utf-8') as file:
        data = yaml.safe_load(file) or {}
        if not isinstance(data, dict):
            raise ValueError(f"Invalid YAML object in {path}")
        return data


def load_runtime_config(device_name: str | None) -> dict:
    """合并全局配置与设备配置。设备配置优先级更高。"""
    config = load_yaml_file(DEFAULT_CONFIG_FILE)

    if device_name:
        device_path = DEFAULT_DEVICES_DIR / f'{device_name}.yaml'
        if not device_path.exists():
            raise FileNotFoundError(f"Device config not found: {device_path}")
        device_config = load_yaml_file(device_path)
        config.update(device_config)
        config['_device_config_path'] = str(device_path)

    return config


def clean_ansi_codes(text: str) -> str:
    """移除 ANSI 转义序列"""
    ansi_escape = re.compile(r'\x1B(?:[@-Z\\-_]|\[[0-?]*[ -/]*[@-~])')
    return ansi_escape.sub('', text)


def clean_output(raw_output: str, command: str) -> str:
    """
    清理串口输出
    - 移除 ANSI 转义序列
    - 移除命令回显
    - 移除多余的空行
    - 处理 \r\n 换行符
    """
    # 移除 ANSI 转义序列
    text = clean_ansi_codes(raw_output)

    # 统一换行符
    text = text.replace('\r\n', '\n').replace('\r', '\n')

    # 移除命令回显（命令本身可能出现在输出开头）
    lines = text.split('\n')
    if lines and command.strip() in lines[0]:
        lines = lines[1:]

    # 移除空行（保留一个空行作为段落分隔）
    cleaned_lines = []
    prev_empty = False
    for line in lines:
        line = line.strip()
        if line:
            cleaned_lines.append(line)
            prev_empty = False
        elif not prev_empty:
            cleaned_lines.append('')
            prev_empty = True

    return '\n'.join(cleaned_lines).strip()


def read_for_duration(ser: serial.Serial, seconds: float) -> str:
    """在给定时间内尽可能读取串口输出。"""
    output = ''
    end_time = time.time() + seconds

    while time.time() < end_time:
        if ser.in_waiting > 0:
            chunk = ser.read(ser.in_waiting).decode('utf-8', errors='replace')
            output += chunk
        time.sleep(0.1)

    return output


def ensure_shell_ready(
    ser: serial.Serial,
    prompt_pattern: str,
    timeout: float,
    username: str | None = None,
    password: str | None = None,
    login_prompt: str = r'login:',
    password_prompt: str = r'Password:'
) -> tuple[str, bool]:
    """确保串口会话已经进入 shell，必要时自动执行登录。"""
    prompt_regex = re.compile(prompt_pattern, re.M)
    login_regex = re.compile(login_prompt)
    password_regex = re.compile(password_prompt)

    ser.write(b'\n')
    ser.flush()
    output = read_for_duration(ser, 1.5)

    if prompt_regex.search(output):
        return output, True

    if not login_regex.search(output):
        ser.write(b'\n')
        ser.flush()
        output += read_for_duration(ser, 2.0)
        if prompt_regex.search(output):
            return output, True

    if login_regex.search(output):
        if not username:
            return output, False

        ser.write((username + '\n').encode('utf-8'))
        ser.flush()
        output += read_for_duration(ser, 1.0)

        password_output, got_password_prompt = wait_for_prompt(ser, password_prompt, timeout)
        output += password_output

        if got_password_prompt:
            if password is None:
                return output, False
            ser.write((password + '\n').encode('utf-8'))
            ser.flush()
            shell_output, got_shell = wait_for_prompt(ser, prompt_pattern, timeout)
            output += shell_output
            return output, got_shell

        if prompt_regex.search(output):
            return output, True

    if password_regex.search(output):
        if password is None:
            return output, False
        ser.write((password + '\n').encode('utf-8'))
        ser.flush()
        shell_output, got_shell = wait_for_prompt(ser, prompt_pattern, timeout)
        output += shell_output
        return output, got_shell

    return output, False


def wait_for_prompt(ser: serial.Serial, prompt_pattern: str, timeout: float) -> tuple[str, bool]:
    """
    等待设备提示符
    返回: (输出内容, 是否成功)
    """
    output = ""
    start_time = time.time()
    prompt_regex = re.compile(prompt_pattern)

    while True:
        # 检查超时
        if time.time() - start_time > timeout:
            return output, False

        # 读取数据
        if ser.in_waiting > 0:
            try:
                chunk = ser.read(ser.in_waiting).decode('utf-8', errors='replace')
                output += chunk

                # 检查是否匹配提示符
                lines = output.split('\n')
                if lines and prompt_regex.search(lines[-1]):
                    return output, True
            except Exception as e:
                print(f"[WARNING] Read error: {e}", file=sys.stderr)

        time.sleep(0.1)


def execute_command(
    port: str,
    command: str,
    baudrate: int = 115200,
    timeout: float = 5.0,
    prompt: str = r'[#$>]',
    username: str | None = None,
    password: str | None = None,
    login_prompt: str = r'login:',
    password_prompt: str = r'Password:',
    log_dir: str = './log'
) -> dict:
    """
    执行串口命令

    返回:
    {
        'success': bool,
        'output': str,
        'raw_output': str,
        'log_file': str,
        'duration': float,
        'error': str
    }
    """
    result = {
        'success': False,
        'output': '',
        'raw_output': '',
        'log_file': '',
        'duration': 0.0,
        'error': ''
    }

    start_time = time.time()

    try:
        # 打开串口
        print(f"[INFO] Opening serial port: {port} @ {baudrate} baud")
        ser = serial.Serial(
            port=port,
            baudrate=baudrate,
            timeout=1,
            bytesize=serial.EIGHTBITS,
            parity=serial.PARITY_NONE,
            stopbits=serial.STOPBITS_ONE
        )

        # 清空缓冲区
        ser.reset_input_buffer()
        ser.reset_output_buffer()

        # 等待设备稳定
        time.sleep(0.5)

        # 确保已经进入 shell，必要时执行登录
        login_output, shell_ready = ensure_shell_ready(
            ser=ser,
            prompt_pattern=prompt,
            timeout=timeout,
            username=username,
            password=password,
            login_prompt=login_prompt,
            password_prompt=password_prompt,
        )

        result['raw_output'] = login_output

        if not shell_ready:
            ser.close()
            result['error'] = 'Failed to reach shell prompt or complete login'
            print(f"[ERROR] {result['error']}", file=sys.stderr)
            return result

        # 发送命令
        print(f"[INFO] Sending command: {command}")
        cmd_bytes = (command + '\n').encode('utf-8')
        ser.write(cmd_bytes)
        ser.flush()

        # 等待响应
        print(f"[INFO] Waiting for response (timeout: {timeout}s)...")
        raw_output, success = wait_for_prompt(ser, prompt, timeout)

        # 关闭串口
        ser.close()

        # 计算耗时
        duration = time.time() - start_time
        result['duration'] = duration
        result['raw_output'] += raw_output

        if success:
            # 清理输出
            cleaned = clean_output(raw_output, command)
            result['output'] = cleaned
            result['success'] = True
            print(f"[SUCCESS] Command completed in {duration:.2f}s")
        else:
            result['error'] = f"Timeout waiting for prompt (waited {timeout}s)"
            result['output'] = raw_output  # 返回原始输出
            print(f"[WARNING] {result['error']}", file=sys.stderr)

    except serial.SerialException as e:
        result['error'] = f"Serial port error: {e}"
        print(f"[ERROR] {result['error']}", file=sys.stderr)
    except Exception as e:
        result['error'] = f"Unexpected error: {e}"
        print(f"[ERROR] {result['error']}", file=sys.stderr)

    # 保存日志
    try:
        log_file = save_log(
            log_dir=log_dir,
            port=port,
            baudrate=baudrate,
            command=command,
            timeout=timeout,
            output=result['output'],
            raw_output=result['raw_output'],
            duration=result['duration'],
            success=result['success'],
            error=result['error']
        )
        result['log_file'] = log_file
        print(f"[INFO] Log saved to: {log_file}")
    except Exception as e:
        print(f"[WARNING] Failed to save log: {e}", file=sys.stderr)

    # 追加到命令历史
    try:
        append_history(log_dir, port, baudrate, command, result['success'])
    except Exception as e:
        print(f"[WARNING] Failed to append history: {e}", file=sys.stderr)

    return result


def save_log(
    log_dir: str,
    port: str,
    baudrate: int,
    command: str,
    timeout: float,
    output: str,
    raw_output: str,
    duration: float,
    success: bool,
    error: str
) -> str:
    """保存日志文件"""
    # 创建日志目录
    log_path = Path(log_dir)
    log_path.mkdir(parents=True, exist_ok=True)

    # 生成日志文件名
    timestamp = datetime.now().strftime('%Y-%m-%d_%H-%M-%S')
    port_name = Path(port).name
    log_file = log_path / f"{timestamp}_{port_name}.log"

    # 写入日志
    with open(log_file, 'w', encoding='utf-8') as f:
        f.write("=== Serial Terminal Log ===\n")
        f.write(f"Time: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n")
        f.write(f"Port: {port}\n")
        f.write(f"Baudrate: {baudrate}\n")
        f.write(f"Timeout: {timeout}s\n")
        f.write(f"Command: {command}\n")
        f.write("---\n")
        f.write("[OUTPUT]\n")
        f.write(output if output else "(no output)")
        f.write("\n---\n")
        f.write("[RAW OUTPUT]\n")
        f.write(raw_output if raw_output else "(no output)")
        f.write("\n---\n")
        f.write("[METADATA]\n")
        f.write(f"Duration: {duration:.2f}s\n")
        f.write(f"Exit: {'Success' if success else 'Failed'}\n")
        if error:
            f.write(f"Error: {error}\n")
        f.write(f"Output Length: {len(output)} bytes\n")
        f.write(f"Raw Output Length: {len(raw_output)} bytes\n")

    return str(log_file)


def append_history(log_dir: str, port: str, baudrate: int, command: str, success: bool):
    """
    追加命令到历史记录

    格式: YYYY-MM-DD HH:MM:SS | port | baudrate | command | status
    """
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


def main():
    parser = argparse.ArgumentParser(description='Execute command on serial device')
    parser.add_argument('--port', help='Serial port path (e.g., /dev/ttyUSB0)')
    parser.add_argument('--device', help='Device config name under devices/ (e.g., rock3c)')
    parser.add_argument('--command', required=True, help='Command to execute')
    parser.add_argument('--baudrate', type=int, help='Baud rate (default: from device/global config or 115200)')
    parser.add_argument('--timeout', type=float, help='Timeout in seconds (default: from device/global config or 5.0)')
    parser.add_argument('--prompt', help='Prompt regex pattern (default: from device/global config or [#$>])')
    script_dir = Path(__file__).resolve().parent.parent
    default_log_dir = str(script_dir / 'log')
    parser.add_argument('--log-dir', default=default_log_dir, help=f'Log directory (default: {default_log_dir})')

    args = parser.parse_args()

    try:
        runtime_config = load_runtime_config(args.device)
    except Exception as error:
        print(f"[ERROR] Failed to load config: {error}", file=sys.stderr)
        sys.exit(2)

    port = args.port or runtime_config.get('port')
    baudrate = args.baudrate or runtime_config.get('baudrate') or runtime_config.get('default_baudrate', 115200)
    timeout = args.timeout or runtime_config.get('timeout') or runtime_config.get('default_timeout', 5.0)
    prompt = args.prompt or runtime_config.get('prompt') or runtime_config.get('default_prompt', r'[#$>]')
    username = runtime_config.get('username')
    password = runtime_config.get('password')
    login_prompt = runtime_config.get('login_prompt', r'login:')
    password_prompt = runtime_config.get('password_prompt', r'Password:')

    if not port:
        print('[ERROR] Serial port is required. Provide --port or configure it in devices/<name>.yaml', file=sys.stderr)
        sys.exit(2)

    if args.device and runtime_config.get('_device_config_path'):
        print(f"[INFO] Using device config: {runtime_config['_device_config_path']}")
    print(f"[INFO] Effective settings: port={port}, baudrate={baudrate}, timeout={timeout}, prompt={prompt}")

    # 执行命令
    result = execute_command(
        port=port,
        command=args.command,
        baudrate=baudrate,
        timeout=timeout,
        prompt=prompt,
        username=username,
        password=password,
        login_prompt=login_prompt,
        password_prompt=password_prompt,
        log_dir=args.log_dir
    )

    # 输出结果
    print("\n" + "="*60)
    if result['success']:
        print("[RESULT]")
        print(result['output'])
        print("="*60)
        sys.exit(0)
    else:
        print(f"[FAILED] {result['error']}")
        if result['output']:
            print("\n[PARTIAL OUTPUT]")
            print(result['output'])
        print("="*60)
        sys.exit(1)


if __name__ == '__main__':
    main()
