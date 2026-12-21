FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI:append = " \
    file://0001-isp-vvcam-add-IMX219-sensor-driver.patch \
    file://0002-isp-vvcam-add-OV5647-sensor-driver.patch \
    file://0003-isp-vvcam-retry-OV5647-chip-ID-read.patch \
    file://0004-Add-imx258-sensor-support.patch;patchdir=../.. \
    file://0005-Add-ar0830-sensor-support.patch;patchdir=../.. \
    file://0006-media-ar0830-add-1080p-crop-mode-and-clock-aware-tim.patch;patchdir=../.. \
"
