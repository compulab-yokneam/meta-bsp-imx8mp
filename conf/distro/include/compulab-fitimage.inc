# Optional CompuLab i.MX8MP FIT image support.
# Enable from local.conf with:
# require conf/distro/include/compulab-fitimage.inc
COMPULAB_FITIMAGE = "1"

# Wrynose assembles FIT images in a separate recipe using kernel artifacts.
KERNEL_CLASSES:append:pn-linux-compulab:compulab-mx8mp = " kernel-fit-extra-artifacts"
CORE_IMAGE_EXTRA_INSTALL:append:compulab-mx8mp = " linux-yocto-fitimage"
IMAGE_BOOT_FILES:append:compulab-mx8mp = " fitImage"
WKS_FILE_DEPENDS:append:compulab-mx8mp = " linux-yocto-fitimage"

FIT_DESC ?= "CompuLab ${MACHINE} BSP ${CL_RELEASE}"
# Match CONFIG_DEFAULT_FDT_FILE in U-Boot's board/compulab/*/Kconfig.
# compulab-imx8mp uses the UCM target; SBEV selects SBEV_UCMIMX8PLUS.
COMPULAB_FIT_DEFAULT_DTB:compulab-imx8mp = "ucm-imx8m-plus.dtb"
COMPULAB_FIT_DEFAULT_DTB:ucm-imx8m-plus = "ucm-imx8m-plus.dtb"
COMPULAB_FIT_DEFAULT_DTB:ucm-imx8m-plus-sbev = "sbev-ucmimx8plus.dtb"
COMPULAB_FIT_DEFAULT_DTB:mcm-imx8m-plus = "mcm-imx8m-plus.dtb"
COMPULAB_FIT_DEFAULT_DTB:mcm-imx8pv2 = "mcm-imx8pv2.dtb"
COMPULAB_FIT_DEFAULT_DTB:som-imx8m-plus = "som-imx8m-plus.dtb"
COMPULAB_FIT_DEFAULT_DTB:iot-gate-imx8plus = "iot-gate-imx8plus.dtb"
COMPULAB_FIT_DEFAULT_DTB:iot-gate-imx8pv2 = "iot-gate-imx8pv2.dtb"
COMPULAB_FIT_DEFAULT_DTB:iotdin-imx8p = "iotdin-imx8p.dtb"
FIT_CONF_DEFAULT_DTB ?= "${COMPULAB_FIT_DEFAULT_DTB}"
UBOOT_LOADADDRESS ?= "0x40480000"
UBOOT_ENTRYPOINT ?= "0x40480000"
UBOOT_DTB_LOADADDRESS ?= "0x43000000"
UBOOT_DTBO_LOADADDRESS ?= "0x43800000"
