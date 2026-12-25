FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

# Keep these settings local to libcamera and opt in through DISTRO_FEATURES.
OVERRIDES:append = "${@bb.utils.contains('DISTRO_FEATURES', 'libcamera-imx', ':libcamera-imx', '', d)}"

LIBCAMERA_PIPELINES:libcamera-imx = "rkisp1,imx8-isi,uvcvideo"
PACKAGECONFIG:append:libcamera-imx = " gst dng"
SRC_URI:append:libcamera-imx = " \
    file://0001-ipa-libipa-fix-non-contiguous-frame-contexts.patch \
    file://0002-ipa-handle-absent-optional-colour-gain-calibration.patch \
    file://0003-rkisp1-add-imx477-baseline-and-explicit-metering.patch \
    file://0004-ipa-grey-awb-allow-absent-temperature-calibration.patch \
    file://0005-libcamera-make-imx258-fallback-defaults-explicit.patch \
    file://0006-libcamera-add-ar0830-linear-raw10-baseline.patch \
    file://0007-libcamera-make-ar0830-uncalibrated-fallbacks-explicit.patch \
    file://0008-libcamera-add-ov5647-rkisp1-baseline.patch \
    file://0009-libcamera-add-imx678-rkisp1-baseline.patch \
    file://0010-libcamera-add-imx662-rkisp1-baseline.patch \
    file://0011-rkisp1-enable-imx678-gamma-and-neutral-ccm.patch \
    file://0012-rkisp1-add-imx258-contrast-autofocus.patch \
    file://0013-cam-preserve-script-control-id-map.patch \
    file://0014-rkisp1-refresh-sensor-info-on-configure.patch \
"
