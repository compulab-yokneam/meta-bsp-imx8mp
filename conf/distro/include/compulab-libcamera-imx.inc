# Opt-in libcamera runtime for MCM-iMX8Pv2 with EB-EVCAMRPI or EB-EVCAMIQL.
# Add to local.conf: require conf/distro/include/compulab-libcamera-imx.inc
# Select arch/arm64/configs/libcamera-imx.config through imx8mp.inc.
DISTRO_FEATURES:append = " libcamera-imx"

# Version preference must be global so it controls recipe selection.
PREFERRED_VERSION_libcamera = "0.6.0"

# This BSP bundles the in-tree camera drivers in kernel-modules.
IMAGE_INSTALL:append:mcm-imx8pv2 = " kernel-modules libcamera libcamera-gst libcamera-imx-config"
