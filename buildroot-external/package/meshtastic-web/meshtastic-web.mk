################################################################################
#
# meshtastic-web
#
################################################################################

# Version is read from meshtastic firmware's bin/web.version
MESHTASTIC_WEB_VERSION = 2.6.7
MESHTASTIC_WEB_SITE = https://github.com/meshtastic/web/releases/download/v$(MESHTASTIC_WEB_VERSION)
MESHTASTIC_WEB_SOURCE = build.tar
MESHTASTIC_WEB_LICENSE = GPL-3.0
MESHTASTIC_WEB_LICENSE_FILES = LICENSE

# Extract and decompress gzipped files
define MESHTASTIC_WEB_EXTRACT_CMDS
	mkdir -p $(@D)/web
	tar -xf $(MESHTASTIC_WEB_DL_DIR)/$(MESHTASTIC_WEB_SOURCE) -C $(@D)/web
	find $(@D)/web -name "*.gz" -exec gzip -d {} \;
endef

# Install web files to target
define MESHTASTIC_WEB_INSTALL_TARGET_CMDS
	mkdir -p $(TARGET_DIR)/usr/share/meshtasticd/web
	cp -r $(@D)/web/* $(TARGET_DIR)/usr/share/meshtasticd/web/
	mkdir -p $(TARGET_DIR)/etc/meshtasticd/ssl
endef

$(eval $(generic-package))
