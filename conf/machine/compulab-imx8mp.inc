CL_RELEASE ?= "compulab-5.0"

MACHINEOVERRIDES =. "imx-boot-container:mx8:mx8m:mx8mp:compulab-mx8mp:"

require conf/machine/include/imx-base.inc
require conf/machine/include/arm/armv8a/tune-cortexa53.inc
require include/compulab-imx8mp-groups.inc

DEFAULTTUNE:use-mainline-bsp = "cortexa53-crypto"
DEFAULTTUNE:use-nxp-bsp = "cortexa53-crypto"

MACHINE_FEATURES += " pci wifi bluetooth "
MACHINE_FEATURES:append:use-nxp-bsp = " optee "

# meta-imx removes this legacy feature globally. Keep it available for the
# MCM/SOM payloads and grouped images, which ship the corresponding firmware.
MACHINE_FEATURES_IMX_REMOVALS:remove:compulab-mx8mp = "mrvl8997"

IMX_DEFAULT_BOOTLOADER:use-mainline-bsp = "u-boot-compulab"
IMX_DEFAULT_BOOTLOADER:use-nxp-bsp = "u-boot-compulab"
IMX_DEFAULT_BOOTLOADER:mx8m-generic-bsp = "u-boot-compulab"
UBOOT_PROVIDES_BOOT_CONTAINER:mx8m-generic-bsp = "1"

ATF_PLATFORM = "imx8mp"
ATF_LOAD_ADDR = "0x970000"

# Use one kernel configuration for the entire CompuLab i.MX8MP family.
KERNEL_CONFIG = "compulab_v8_defconfig"

# Extra firmware package name, that is required to build boot container for fslc bsp
IMX_EXTRA_FIRMWARE = "firmware-imx-8m"

# Set DDR FIRMWARE
DDR_FIRMWARE_VERSION = "202006"
DDR_FIRMWARE_NAME = " \
	lpddr4_pmu_train_1d_dmem_${DDR_FIRMWARE_VERSION}.bin \
	lpddr4_pmu_train_1d_imem_${DDR_FIRMWARE_VERSION}.bin \
	lpddr4_pmu_train_2d_dmem_${DDR_FIRMWARE_VERSION}.bin \
	lpddr4_pmu_train_2d_imem_${DDR_FIRMWARE_VERSION}.bin \
"

# Set imx-mkimage boot target
IMXBOOT_TARGETS = "flash_evk"

IMX_BOOT_SOC_TARGET = "iMX8MP"

# Set Serial console
SERIAL_CONSOLES = "115200;ttymxc1"

LOADADDR = ""
UBOOT_SUFFIX = "bin"
UBOOT_MAKE_TARGET = "all"
IMX_BOOT_SEEK = "32"

OPTEE_BIN_EXT = "8mp"
TEE_LOAD_ADDR = "0x56000000"

IMAGE_INSTALL:append = " \
	kernel-image \
	kernel-modules \
	kernel-devicetree \
"

PREFERRED_PROVIDER_virtual/kernel:compulab-mx8mp = "linux-compulab"
PREFERRED_PROVIDER_virtual/bootloader:compulab-mx8mp = "u-boot-compulab"
PREFERRED_PROVIDER_imx-boot:compulab-mx8mp = "u-boot-compulab"
PREFERRED_PROVIDER_linux-imx-mfgtool:compulab-mx8mp = "linux-compulab-mfgtool"
PREFERRED_PROVIDER_linux-compulab-mfgtool:compulab-mx8mp = "linux-compulab-mfgtool"
PREFERRED_VERSION_libgpiod = "1.6.4"

IMXBOOT_TARGETS_BASENAME = "flash_evk"

PREFERRED_RROVIDER_u-boot-fw-utils = "libubootenv-bin"

# Both recipes are available; set this in local.conf to select 2026.04.
# Family default; a child machine, distro, or local.conf may override it.
PREFERRED_VERSION_u-boot-compulab ??= "2023.04"

MACHINE_FIRMWARE:remove = " linux-firmware-ath10k "

MACHINE_FIRMWARE:append = " linux-firmware-ax200 linux-firmware-ax210 firmware-imx-sdma-imx7d "
MACHINE_FIRMWARE:append = " linux-firmware-iwlwifi-8000c linux-firmware-iwlwifi-8265 "
MACHINE_FIRMWARE:append = " imx-firmware-mrvl "

DISTRO_FEATURES:remove = "sysvinit"

IMX_DEFAULT_BSP = "nxp"

# Default dram configuration
DRAM_CONF ??= "d2d4"

# U-Boot defconfig; the machine specific file
# can have its own variables
UBOOT_CONFIG ??= "sd"
UBOOT_CONFIG_BASENAME = "${MACHINE}"
UBOOT_CONFIG[sd] = "${UBOOT_CONFIG_BASENAME}_defconfig"
UBOOT_CONFIG[mfgtool] = "${UBOOT_CONFIG_BASENAME}_defconfig"

# i.MX8MP does not use System Manager firmware.
SYSTEM_MANAGER_FIRMWARE_NAME:compulab-mx8mp = ""
