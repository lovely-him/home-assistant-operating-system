################################################################################
#
# aic8800
#
################################################################################

AIC8800_VERSION = 445a655fc5fb8deb3f0a558e39c8f9da295c0831
AIC8800_SITE = $(call github,radxa-pkg,aic8800,$(AIC8800_VERSION))
AIC8800_LICENSE = GPL-3.0
AIC8800_LICENSE_FILES = LICENSE

ifeq ($(BR2_PACKAGE_AIC8800_SDIO),y)
AIC8800_MODULE_SUBDIRS += src/SDIO/driver_fw/driver/aic8800
AIC8800_MODULE_MAKE_OPTS += \
	CONFIG_AIC_WLAN_SUPPORT=m \
	CONFIG_AIC8800_WLAN_SUPPORT=m \
	CONFIG_SDIO_SUPPORT=y
endif

ifeq ($(BR2_PACKAGE_AIC8800_USB),y)
AIC8800_MODULE_SUBDIRS += \
	src/USB/driver_fw/drivers/aic8800 \
	src/USB/driver_fw/drivers/aic_btusb
endif

ifeq ($(BR2_PACKAGE_AIC8800_FIRMWARE),y)
ifeq ($(BR2_PACKAGE_AIC8800_USB),y)
define AIC8800_INSTALL_FIRMWARE
	mkdir -p $(TARGET_DIR)/lib/firmware/aic8800D80
	cp -r $(@D)/src/USB/driver_fw/fw/aic8800D80/* $(TARGET_DIR)/lib/firmware/aic8800D80/
endef
else
define AIC8800_INSTALL_FIRMWARE
	mkdir -p $(TARGET_DIR)/lib/firmware/aic8800D80
	cp -r $(@D)/src/SDIO/driver_fw/fw/aic8800D80/* $(TARGET_DIR)/lib/firmware/aic8800D80/
endef
endif
AIC8800_POST_INSTALL_TARGET_HOOKS += AIC8800_INSTALL_FIRMWARE
endif

ifeq ($(BR2_PACKAGE_AIC8800_BT),y)
AIC8800_BT_UART_DEV = $(call qstrip,$(BR2_PACKAGE_AIC8800_BT_UART_DEV))
AIC8800_BT_BAUD     = $(call qstrip,$(BR2_PACKAGE_AIC8800_BT_BAUD))
# /dev/ttyS1 -> dev-ttyS1.device  (strip leading /, replace / with -)
AIC8800_BT_UART_UNIT = $(subst /,-,$(AIC8800_BT_UART_DEV:/%=%)).device

define AIC8800_INSTALL_BT
	$(INSTALL) -D -m 0755 $(BR2_EXTERNAL_HASSOS_PATH)/package/aic8800/aic-bluetooth \
		$(TARGET_DIR)/usr/libexec/aic-bluetooth
	$(SED) 's|@UART_DEV@|$(AIC8800_BT_UART_DEV)|g' \
		$(TARGET_DIR)/usr/libexec/aic-bluetooth
	$(SED) 's|@BAUD@|$(AIC8800_BT_BAUD)|g' \
		$(TARGET_DIR)/usr/libexec/aic-bluetooth
	$(INSTALL) -D -m 0644 $(BR2_EXTERNAL_HASSOS_PATH)/package/aic8800/aic-bluetooth.service \
		$(TARGET_DIR)/usr/lib/systemd/system/aic-bluetooth.service
	$(SED) 's|@UART_DEV@|$(AIC8800_BT_UART_DEV)|g' \
		$(TARGET_DIR)/usr/lib/systemd/system/aic-bluetooth.service
	$(SED) 's|@UART_DEV_UNIT@|$(AIC8800_BT_UART_UNIT)|g' \
		$(TARGET_DIR)/usr/lib/systemd/system/aic-bluetooth.service
	$(INSTALL) -D -m 0644 $(BR2_EXTERNAL_HASSOS_PATH)/package/aic8800/70-aic-bluetooth.preset \
		$(TARGET_DIR)/usr/lib/systemd/system-preset/70-aic-bluetooth.preset
endef
AIC8800_POST_INSTALL_TARGET_HOOKS += AIC8800_INSTALL_BT
endif

$(eval $(kernel-module))
$(eval $(generic-package))
