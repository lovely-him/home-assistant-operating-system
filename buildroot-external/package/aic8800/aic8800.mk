################################################################################
#
# aic8800
#
################################################################################

AIC8800_VERSION = 445a655fc5fb8deb3f0a558e39c8f9da295c0831
AIC8800_SITE = $(call github,radxa-pkg,aic8800,$(AIC8800_VERSION))
AIC8800_LICENSE = GPL-3.0
AIC8800_LICENSE_FILES = LICENSE

AIC8800_MODULE_SUBDIRS = src/SDIO/driver_fw/driver/aic8800
AIC8800_MODULE_MAKE_OPTS = \
	CONFIG_AIC_WLAN_SUPPORT=m \
	CONFIG_AIC8800_WLAN_SUPPORT=m \
	CONFIG_AIC8800_BTLPM_SUPPORT=m \
	CONFIG_SDIO_SUPPORT=y

ifeq ($(BR2_PACKAGE_AIC8800_FIRMWARE),y)
define AIC8800_INSTALL_FIRMWARE
	mkdir -p $(TARGET_DIR)/lib/firmware/aic8800DC
	cp -r $(@D)/src/SDIO/driver_fw/fw/aic8800DC/* $(TARGET_DIR)/lib/firmware/aic8800DC/
endef
AIC8800_POST_INSTALL_TARGET_HOOKS += AIC8800_INSTALL_FIRMWARE
endif

$(eval $(kernel-module))
$(eval $(generic-package))
