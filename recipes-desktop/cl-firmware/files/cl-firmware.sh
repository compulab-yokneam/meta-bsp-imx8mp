#!/bin/bash

EEPROM_CHIP="1 0x50"
COMPULAB_BOOTLOADER_FOLDER="/boot/compulab-bootloader"
FW_MEDIA="/dev/mmcblk2boot0"
TMP_FW="/tmp/$(basename ${FW_MEDIA})"
COMPULAB_UBOOT_VERSION="@COMPULAB_UBOOT_VERSION@"

declare -A clname_oename=()
clname_oename+=( ['iotdin-imx8p']='iotdin-imx8p' )
clname_oename+=( ['iotg-imx8plus']='iot-gate-imx8plus' )
clname_oename+=( ['iotg-imx8pv2']='iot-gate-imx8pv2' )
clname_oename+=( ['mcm-imx8plus']='mcm-imx8m-plus' )
clname_oename+=( ['ucm-imx8plus']='ucm-imx8m-plus' )
clname_oename+=( ['som-imx8plus']='som-imx8m-plus' )

for machine in iot-gate-imx8plus iot-gate-imx8pv2 iotdin-imx8p \
    mcm-imx8m-plus mcm-imx8pv2 som-imx8m-plus ucm-imx8m-plus \
    ucm-imx8m-plus-sbev; do
    clname_oename[${machine}]=${machine}
done

declare -A dram_map=()
dram_map+=( ['d1']='d1d8' )
dram_map+=( ['d2']='d2d4' )
dram_map+=( ['d4']='d2d4' )
dram_map+=( ['d8']='d1d8' )

function firmware_name() {

eeprom_data=$(eeprom-util read ${EEPROM_CHIP} 2>/dev/null)
dev_name=$(printf '%s\n' "${eeprom_data}" | awk '(/Product Name/)&&($0=tolower($NF))')
dev_name=${dev_name:-"bad"}
device_name=${clname_oename[${dev_name}]:-"empty_eeprom"}

if [ "${COMPULAB_UBOOT_VERSION}" = "2026.04" ]; then
    firmware="imx-boot_${device_name}"
else
    dram_size=$(printf '%s\n' "${eeprom_data}" | awk '(/Product Options/)&&($0=tolower($NF))&&(gsub(/-/,"\n"))' | sed -n '/^d/p')
    dram_size=${dram_size:-"bad"}
    device_dram_size=${dram_map[${dram_size}]:-"empty_eeprom"}
    firmware="imx-boot_${device_name}_${device_dram_size}"
fi

echo "cl-firmware: firmware_name ${firmware}" > /dev/kmsg
echo "${firmware}"

}

nothing_to_do() {
	echo "cl-firmware: Already updated" > /dev/kmsg
	[ -e /boot/$(basename ${FW_FILE}) ] || ln -fs ${FW_FILE} /boot/
	rm -rf ${TMP_FW}
	exit 0
}

fast_boot() {
	for _c in s u b;do
		echo ${_c} > /proc/sysrq-trigger
	done
}

validate_firmware() {

FW_FILE=${COMPULAB_BOOTLOADER_FOLDER}/$(firmware_name)

echo "cl-firmware: validate_firmware ${FW_FILE}" > /dev/kmsg

if [ -f ${FW_FILE} ];then
	FW_SIZE=$(stat --format=%s ${FW_FILE})
	dd if=${FW_MEDIA} of=${TMP_FW} bs=${FW_SIZE} count=1 &>/dev/null
	diff ${FW_FILE} ${TMP_FW} &>/dev/null && nothing_to_do || {
		echo "cl-firmware: QUIET=Yes SRC=${FW_FILE} DST=${FW_MEDIA} cl-uboot.work" > /dev/kmsg
		QUIET=Yes SRC=${FW_FILE} DST=${FW_MEDIA} cl-uboot.work
		dd if=${FW_MEDIA} of=${TMP_FW} bs=${FW_SIZE} count=1 &>/dev/null
		diff ${FW_FILE} ${TMP_FW} &>/dev/null && fast_boot || true
		echo "cl-firmware: Update failed" > /dev/kmsg
	}
fi
}

validate_firmware
