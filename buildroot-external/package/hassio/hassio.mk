################################################################################
#
# HAOS
#
################################################################################

HASSIO_VERSION = 1.0.0
HASSIO_LICENSE = Apache License 2.0
# HASSIO_LICENSE_FILES = $(BR2_EXTERNAL_HAOS_PATH)/../LICENSE
HASSIO_SITE = $(BR2_EXTERNAL_HAOS_PATH)/package/hassio
HASSIO_SITE_METHOD = local
HASSIO_VERSION_URL_DEFAULT = https://version.home-assistant.io/{channel}.json
ifeq ($(BR2_PACKAGE_HASSIO_CHANNEL_STABLE),y)
HASSIO_VERSION_CHANNEL = stable
else ifeq ($(BR2_PACKAGE_HASSIO_CHANNEL_BETA),y)
HASSIO_VERSION_CHANNEL = beta
else ifeq ($(BR2_PACKAGE_HASSIO_CHANNEL_DEV),y)
HASSIO_VERSION_CHANNEL = dev
endif

HASSIO_VERSION_URL_TEMPLATE = $(call qstrip,$(BR2_PACKAGE_HASSIO_VERSION_URL))
HASSIO_VERSION_JSON_URL = $(subst {channel},$(HASSIO_VERSION_CHANNEL),$(HASSIO_VERSION_URL_TEMPLATE))
HASSIO_OS_UPDATE_REPO = $(call qstrip,$(BR2_PACKAGE_HASSIO_OS_UPDATE_REPO))

# Pass only a non-default http(s) URL on to the Supervisor
ifneq ($(HASSIO_VERSION_URL_TEMPLATE),$(HASSIO_VERSION_URL_DEFAULT))
ifneq ($(filter http://% https://%,$(HASSIO_VERSION_URL_TEMPLATE)),)
HASSIO_SUPERVISOR_VERSION_URL = $(HASSIO_VERSION_URL_TEMPLATE)
endif
endif

# The Supervisor accepts only one of the two update source overrides
ifeq ($(BR2_PACKAGE_HASSIO),y)
ifneq ($(HASSIO_SUPERVISOR_VERSION_URL),)
ifneq ($(HASSIO_OS_UPDATE_REPO),)
$(error BR2_PACKAGE_HASSIO_OS_UPDATE_REPO can't be combined with an http(s) BR2_PACKAGE_HASSIO_VERSION_URL)
endif
endif
endif

HASSIO_CONTAINER_IMAGES_ARCH = supervisor dns audio observer core \
	$(call qstrip,$(BR2_PACKAGE_HASSIO_EXTRA_IMAGES))

# Whether to preload the full Home Assistant Core image into the data
# partition. When enabled the first boot works without network access, but
# the resulting image grows by several GB. Override on the command line to
# build a lean image that pulls Core on first boot instead:
#
#   make O=output/rk3566_k11c rk3566_k11c HASSIO_CORE_FULL=n
#
# Note that changing this value does not retrigger the package build, so run
# "make O=output/rk3566_k11c hassio-dirclean" before rebuilding.
HASSIO_CORE_FULL ?= y

ifeq ($(HASSIO_CORE_FULL),y)
define HASSIO_CONFIGURE_CMDS
	curl -fsSL -o $(@D)/version-source.json '$(HASSIO_VERSION_JSON_URL)'
	# Deploy full Core image so first boot doesn't need network to pull it
	# Set .core to the actual version from .homeassistant.{machine} instead of "landingpage"
	jq --arg machine '$(call qstrip,$(BR2_PACKAGE_HASSIO_MACHINE))' \
		'.core = .homeassistant[$$machine]' \
		$(@D)/version-source.json > $(@D)/version.json
	# os-release fields read by post-build.sh and create-data-partition.sh
	jq -e -r --arg arch '$(call qstrip,$(BR2_PACKAGE_HASSIO_ARCH))' \
		--arg version_url '$(HASSIO_SUPERVISOR_VERSION_URL)' \
		--arg os_update_repo '$(HASSIO_OS_UPDATE_REPO)' \
		-f $(BR2_EXTERNAL_HAOS_PATH)/package/hassio/os-release.jq \
		$(@D)/version.json > $(@D)/os-release.supervisor
endef
else
define HASSIO_CONFIGURE_CMDS
	curl -fsSL -o $(@D)/version-source.json '$(HASSIO_VERSION_JSON_URL)'
	# Deploy only landing page for "core" by setting version to "landingpage"
	jq '.core = "landingpage"' $(@D)/version-source.json > $(@D)/version.json
	# os-release fields read by post-build.sh and create-data-partition.sh
	jq -e -r --arg arch '$(call qstrip,$(BR2_PACKAGE_HASSIO_ARCH))' \
		--arg version_url '$(HASSIO_SUPERVISOR_VERSION_URL)' \
		--arg os_update_repo '$(HASSIO_OS_UPDATE_REPO)' \
		-f $(BR2_EXTERNAL_HAOS_PATH)/package/hassio/os-release.jq \
		$(@D)/version.json > $(@D)/os-release.supervisor
endef
endif

define HASSIO_BUILD_CMDS
	$(Q)mkdir -p $(@D)/images
	$(Q)mkdir -p $(HASSIO_DL_DIR)
	$(foreach image,$(HASSIO_CONTAINER_IMAGES_ARCH),\
		$(BR2_EXTERNAL_HAOS_PATH)/package/hassio/fetch-container-image.sh \
			$(BR2_PACKAGE_HASSIO_ARCH) $(BR2_PACKAGE_HASSIO_MACHINE) $(@D)/version.json $(image) "$(HASSIO_DL_DIR)" "$(@D)/images"
	)
endef

HASSIO_INSTALL_IMAGES = YES

define HASSIO_INSTALL_IMAGES_CMDS
	$(BR2_EXTERNAL_HAOS_PATH)/package/hassio/create-data-partition.sh "$(@D)" "$(BINARIES_DIR)" "$(HASSIO_VERSION_CHANNEL)" "$(DOCKER_ENGINE_VERSION)"
endef

$(eval $(generic-package))
