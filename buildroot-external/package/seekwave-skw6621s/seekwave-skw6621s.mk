################################################################################
#
# seekwave-skw6621s
#
# SEEKWAVE SWT6621S WiFi/BT driver for KICKPI K11C, built FROM SOURCE with
# the HAOS kernel - the same approach the Rockchip SDK uses
# (device/rockchip/common/scripts/post-wifibt.sh):
#   make -C <kernel> M=drivers/skw6621s modules CONFIG_SKW6621S=y
#
# The SKW6621 module contains a SEEKWAVE vs6621s chip (SDIO 1ffe:6621), NOT
# a Broadcom part. Building from source with the HAOS kernel makes the module
# ABI match the running kernel exactly. (Prebuilt SDK .ko crashed the kernel:
# ABI mismatch - __cond_resched / PREEMPT-dependent layout, etc.)
#
# Source snapshot: Rockchip SDK external/rkwifibt/drivers/skw6621s
# (v1.1.0), bundled as seekwave-skw6621s-1.1.0.tar.gz with top dir skw6621s/.
# The source Makefile exports its own per-driver CONFIG switches, so
# building just needs CONFIG_SKW6621S=y (gates BT parts; WiFi builds anyway).
#
# Produces: skw_sdio_lite.ko (chip boot) + swt6621s_wifi.ko (cfg80211 WiFi)
# + skwbt.ko (SDIO BT, hci0). BT follows the same "build from source with
# the HAOS kernel" method as the SDK's post-wifibt.sh (fixed there to pass
# CONFIG_SKW_BT=m so skwbt is actually built for kernel 6.1; same fix here).
#
################################################################################

SEEKWAVE_SKW6621S_VERSION = 1.1.0
SEEKWAVE_SKW6621S_SOURCE = seekwave-skw6621s-$(SEEKWAVE_SKW6621S_VERSION).tar.gz
SEEKWAVE_SKW6621S_SITE = file://$(BR2_EXTERNAL_HAOS_PATH)/package/seekwave-skw6621s
SEEKWAVE_SKW6621S_SITE_METHOD = file
SEEKWAVE_SKW6621S_LICENSE = Proprietary
SEEKWAVE_SKW6621S_DEPENDENCIES = linux

# Kernel release (== uname -r; board kernel.config clears LOCALVERSION).
SEEKWAVE_SKW6621S_KVER = 6.1.141

# aic8800-style kernel-module package: builds M=$(@D) (the source tree after
# stripping the skw6621s/ top dir) against the HAOS kernel.
# CONFIG_SKW_BT=m makes skwbt/Makefile emit skwbt.ko (the SDIO BT driver).
SEEKWAVE_SKW6621S_MODULE_MAKE_OPTS = CONFIG_SKW6621S=y CONFIG_SKW_BT=m

$(eval $(kernel-module))

# kernel-module already installs the .ko under /lib/modules/<kver>/extra/.
# Also drop the two WiFi modules at a flat path used by the loader service,
# and install firmware + systemd service/preset.
define SEEKWAVE_SKW6621S_INSTALL_EXTRA
	# 1. driver modules -> /lib/modules/<kver>/ (flat, service uses these)
	$(INSTALL) -D -m 0644 $(@D)/seekwaveplatform_lite/skw_sdio_lite.ko \
		$(TARGET_DIR)/lib/modules/$(SEEKWAVE_SKW6621S_KVER)/skw_sdio_lite.ko
	$(INSTALL) -D -m 0644 $(@D)/swt6621s_wifi/swt6621s_wifi.ko \
		$(TARGET_DIR)/lib/modules/$(SEEKWAVE_SKW6621S_KVER)/swt6621s_wifi.ko
	$(INSTALL) -D -m 0644 $(@D)/skwbt/skwbt.ko \
		$(TARGET_DIR)/lib/modules/$(SEEKWAVE_SKW6621S_KVER)/skwbt.ko
	# 2. firmware -> /lib/firmware/ (request_firmware lookup path)
	mkdir -p $(TARGET_DIR)/lib/firmware
	cp $(BR2_EXTERNAL_HAOS_PATH)/package/seekwave-skw6621s/files/firmware/SWT6621S_* \
		$(TARGET_DIR)/lib/firmware/
	# BT NV calibration (requested by skwbt as "sv6160lite.nvbin")
	cp $(BR2_EXTERNAL_HAOS_PATH)/package/seekwave-skw6621s/files/firmware/sv6160lite.nvbin \
		$(TARGET_DIR)/lib/firmware/
	# 3. systemd loader service + preset
	$(INSTALL) -D -m 0644 $(BR2_EXTERNAL_HAOS_PATH)/package/seekwave-skw6621s/seekwave-wifi.service.in \
		$(TARGET_DIR)/usr/lib/systemd/system/seekwave-wifi.service
	$(SED) 's|@KERNEL_VER@|$(SEEKWAVE_SKW6621S_KVER)|g' \
		$(TARGET_DIR)/usr/lib/systemd/system/seekwave-wifi.service
	$(INSTALL) -D -m 0644 $(BR2_EXTERNAL_HAOS_PATH)/package/seekwave-skw6621s/70-seekwave-wifi.preset \
		$(TARGET_DIR)/usr/lib/systemd/system-preset/70-seekwave-wifi.preset
endef
SEEKWAVE_SKW6621S_POST_INSTALL_TARGET_HOOKS += SEEKWAVE_SKW6621S_INSTALL_EXTRA

$(eval $(generic-package))
