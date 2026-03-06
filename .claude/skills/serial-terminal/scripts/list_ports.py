#!/usr/bin/env python3
"""
List available serial ports
列出所有可用的串口设备
"""

import sys

try:
    import serial.tools.list_ports
except ImportError:
    print("[ERROR] pyserial not installed. Please run: pip install pyserial", file=sys.stderr)
    sys.exit(1)


def list_serial_ports():
    """列出所有可用的串口"""
    ports = serial.tools.list_ports.comports()

    if not ports:
        print("[INFO] No serial ports found")
        return []

    print("Available serial ports:")
    port_list = []
    for i, port in enumerate(ports):
        print(f"  [{i}] {port.device} - {port.description}")
        if port.manufacturer:
            print(f"      Manufacturer: {port.manufacturer}")
        if port.serial_number:
            print(f"      Serial Number: {port.serial_number}")
        port_list.append(port.device)

    return port_list


def main():
    ports = list_serial_ports()

    # 输出机器可读的格式（用于脚本解析）
    if ports:
        print("\n[PORTS]")
        for port in ports:
            print(port)
        sys.exit(0)
    else:
        sys.exit(1)


if __name__ == '__main__':
    main()
