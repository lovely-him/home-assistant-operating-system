################################################################################
#
# orcania
#
################################################################################

ORCANIA_VERSION = 2.3.3
ORCANIA_SITE = $(call github,babelouest,orcania,v$(ORCANIA_VERSION))
ORCANIA_LICENSE = LGPL-2.1+
ORCANIA_LICENSE_FILES = LICENSE
ORCANIA_INSTALL_STAGING = YES

$(eval $(cmake-package))
