FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

# Keep these settings local to libcamera and opt in through DISTRO_FEATURES.
OVERRIDES:append = "${@bb.utils.contains('DISTRO_FEATURES', 'libcamera-imx', ':libcamera-imx', '', d)}"

LIBCAMERA_PIPELINES:libcamera-imx = "rkisp1,imx8-isi,uvcvideo"
PACKAGECONFIG:append:libcamera-imx = " gst"
SRC_URI:append:libcamera-imx = " file://0001-ipa-libipa-fix-non-contiguous-frame-contexts.patch"
