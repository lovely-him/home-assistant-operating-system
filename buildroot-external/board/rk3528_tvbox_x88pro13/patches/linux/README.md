This directory contains kernel patches for the X88Pro13 (RK3528) board.

## Patches

### 0001 - Board DTS
`0001-arm64-dts-rockchip-Add-X88Pro13-board.patch`
Adds the X88Pro13 device tree to the mainline kernel. Created from vendor DTS analysis.

### USB 2.0 Patches (must be downloaded)
Jonas Karlman's RK3528 USB 2.0 patch series (v1, 2025-07-23) must be downloaded
and placed in this directory. These patches add USB host and OTG support for RK3528.

Source: https://patchew.org/linux/20250723122323.2344916-1-jonas@kwiboo.se/

Download each patch from the series:

```bash
# From the patches directory:
cd buildroot-external/board/rk3528_tvbox_x88pro13/patches/linux/

# Download the 11 patches in the USB series
# Note: patch numbers 0002-0012 are reserved for USB patches
# Verify patches apply cleanly to kernel 6.18.13 before building

# The patches cover:
# - dt-bindings: phy: rockchip,inno-usb2phy: Add RK3528
# - phy: rockchip: inno-usb2: Add RK3528 support
# - dt-bindings: usb: rockchip,dwc3: Add RK3528
# - usb: dwc3: of-simple: Add RK3528 compatible
# - arm64: dts: rockchip: rk3528: Add USB nodes
# - arm64: dts: rockchip: Enable USB on various RK3528 boards
```

Some of these patches may already be merged into kernel 6.18. Check before applying.
If a patch fails to apply, it likely means the content is already in the kernel.
