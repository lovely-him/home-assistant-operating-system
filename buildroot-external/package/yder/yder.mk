################################################################################
#
# yder
#
################################################################################

YDER_VERSION = 1.4.20
YDER_SITE = $(call github,babelouest,yder,v$(YDER_VERSION))
YDER_LICENSE = LGPL-2.1+
YDER_LICENSE_FILES = LICENSE
YDER_INSTALL_STAGING = YES
YDER_DEPENDENCIES = orcania

YDER_CONF_OPTS = \
	-DWITH_JOURNALD=OFF

$(eval $(cmake-package))
