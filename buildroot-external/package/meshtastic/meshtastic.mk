################################################################################
#
# Meshtastic Native Daemon
#
################################################################################

MESHTASTIC_VERSION = v2.7.15.567b8ea
MESHTASTIC_SITE = https://github.com/meshtastic/firmware.git
MESHTASTIC_SITE_METHOD = git
MESHTASTIC_GIT_SUBMODULES = YES
MESHTASTIC_LICENSE = GPL-3.0
MESHTASTIC_LICENSE_FILES = LICENSE

MESHTASTIC_DEPENDENCIES = \
	yaml-cpp \
	libgpiod \
	bluez5_utils \
	libusb \
	libuv \
	openssl \
	i2c-tools

ifeq ($(BR2_PACKAGE_MESHTASTIC_WEB_SUPPORT),y)
MESHTASTIC_DEPENDENCIES += ulfius meshtastic-web
MESHTASTIC_WEB_BUILD_FLAGS = -lssl -lcrypto -lorcania -lyder -lulfius
endif

# 使用系统 pip 安装 PlatformIO（Buildroot host-python3 没有 SSL 支持）
define MESHTASTIC_INSTALL_PLATFORMIO
	/usr/bin/pip3 install --no-cache-dir platformio==6.1.16
endef

MESHTASTIC_PRE_BUILD_HOOKS += MESHTASTIC_INSTALL_PLATFORMIO

# 构建 meshtasticd（参考 OpenWrt meshtasticd Makefile）
define MESHTASTIC_BUILD_CMDS
	cd $(@D) && \
	TARGET_AR="$(TARGET_AR)" \
	TARGET_AS="$(TARGET_CC) -c $(TARGET_ASFLAGS)" \
	TARGET_CC="$(TARGET_CC)" \
	TARGET_CXX="$(TARGET_CXX)" \
	TARGET_LDFLAGS="$(TARGET_LDFLAGS)" \
	TARGET_CFLAGS="$(TARGET_CFLAGS)" \
	TARGET_CXXFLAGS="$(TARGET_CXXFLAGS)" \
	TARGET_LD="$(TARGET_LD)" \
	TARGET_OBJCOPY="$(TARGET_CROSS)objcopy" \
	TARGET_RANLIB="$(TARGET_RANLIB)" \
	PLATFORMIO_BUILD_FLAGS="-Os -ffunction-sections -fdata-sections -Wl,--gc-sections $(MESHTASTIC_WEB_BUILD_FLAGS)" \
	PLATFORMIO_CORE_DIR=$(@D)/.pio/core \
	PLATFORMIO_LIBDEPS_DIR=$(@D)/.pio/libdeps \
	PLATFORMIO_PACKAGES_DIR=$(@D)/.pio/packages \
	PLATFORMIO_SETTING_ENABLE_TELEMETRY=0 \
	/usr/bin/python3 -m platformio run --environment buildroot
endef

# 安装二进制文件和配置
define MESHTASTIC_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/.pio/build/buildroot/program \
		$(TARGET_DIR)/usr/bin/meshtasticd
	$(INSTALL) -D -m 0644 $(@D)/bin/config-dist.yaml \
		$(TARGET_DIR)/etc/meshtasticd/config.yaml
	mkdir -p $(TARGET_DIR)/var/lib/meshtasticd
	mkdir -p $(TARGET_DIR)/etc/meshtasticd/config.d
	mkdir -p $(TARGET_DIR)/etc/meshtasticd/available.d
	mkdir -p $(TARGET_DIR)/etc/meshtasticd/ssl
	cp -dpfr $(@D)/bin/config.d/* $(TARGET_DIR)/etc/meshtasticd/available.d/
endef

# 安装 systemd 服务
define MESHTASTIC_INSTALL_INIT_SYSTEMD
	$(INSTALL) -D -m 0644 $(BR2_EXTERNAL_HASSOS_PATH)/package/meshtastic/meshtasticd.service \
		$(TARGET_DIR)/usr/lib/systemd/system/meshtasticd.service
endef

$(eval $(generic-package))
