################################################################################
#
# ulfius
#
################################################################################

ULFIUS_VERSION = 2.7.15
ULFIUS_SITE = $(call github,babelouest,ulfius,v$(ULFIUS_VERSION))
ULFIUS_LICENSE = LGPL-2.1+
ULFIUS_LICENSE_FILES = LICENSE
ULFIUS_INSTALL_STAGING = YES
ULFIUS_DEPENDENCIES = orcania yder libmicrohttpd

ULFIUS_CONF_OPTS = \
	-DWITH_JANSSON=OFF \
	-DWITH_CURL=OFF \
	-DWITH_GNUTLS=OFF \
	-DWITH_WEBSOCKET=OFF \
	-DBUILD_UWSC=OFF

$(eval $(cmake-package))
