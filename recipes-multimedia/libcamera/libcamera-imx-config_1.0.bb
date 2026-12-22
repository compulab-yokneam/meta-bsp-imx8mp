# SPDX-License-Identifier: MIT
SUMMARY = "Runtime selection for MCM-iMX8Pv2 libcamera camera trees"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

SRC_URI = "file://libcamera-imx.conf file://imx8-isp-libcamera.conf"
S = "${UNPACKDIR}"

inherit allarch
COMPATIBLE_MACHINE = "(mcm-imx8pv2)"

# Allow upgrades from the original sensor-specific package name.
RPROVIDES:${PN} = "libcamera-imx477-config"
RREPLACES:${PN} = "libcamera-imx477-config"
RCONFLICTS:${PN} = "libcamera-imx477-config"

do_install() {
    install -d ${D}${sysconfdir}/modprobe.d
    install -m 0644 ${UNPACKDIR}/libcamera-imx.conf ${D}${sysconfdir}/modprobe.d/
    install -d ${D}${sysconfdir}/systemd/system/imx8-isp.service.d
    install -m 0644 ${UNPACKDIR}/imx8-isp-libcamera.conf \
        ${D}${sysconfdir}/systemd/system/imx8-isp.service.d/libcamera.conf
}

FILES:${PN} = "${sysconfdir}/modprobe.d/libcamera-imx.conf ${sysconfdir}/systemd/system/imx8-isp.service.d/libcamera.conf"
