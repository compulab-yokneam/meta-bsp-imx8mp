# MCM-iMX8Pv2 IMX258 with libcamera

IMX258 uses the EB-EVCAMIQL adapter, the in-tree IMX258 driver, mainline
CSIS receiver, rkisp1 ISP and DW100 converter. Separate overlays select CSI1
(I2C5, CSIS0, ISP0) and CSI2 (I2C6, CSIS1, ISP1). The user verified capture
separately on both connectors. A short simultaneous dual-IMX258 compositor
run also completed successfully; sustained capture and image quality still
require validation. Both ISPs share the DW100 converter.

## Build and boot

Enable the existing common profile in `conf/local.conf`:

```bitbake
require conf/distro/include/compulab-libcamera-imx.inc
```

The selected kernel source must contain `linux-compulab` commit
`7ae70b98b3f1` or later, which provides the separate libcamera driver identities.
The recipe uses `AUTOREV`; publish that commit on its configured branch or
supply the source through an enabled devtool workspace.
The profile selects `libcamera-imx.config`, including `VIDEO_IMX258`,
`VIDEO_DW9714` and the Si5351 clock driver. It also installs `kernel-modules`, libcamera, its GStreamer
plugin and the shared `libcamera-imx-config` runtime configuration.

```sh
bitbake virtual/kernel kernel-module-isp-vvcam libcamera libcamera-imx-config
```

Deploy the matching kernel and modules. Boot with
`mcm-imx8pv2-libcamera-base.dtb`, the required carrier/display overlays and
one of these camera overlays:

| Connector | Overlay |
| --- | --- |
| CSI1 | `mcm-imx8pv2-imx258-libcamera-csi1.dtbo` |
| CSI2 | `mcm-imx8pv2-imx258-libcamera-csi2.dtbo` |

Both camera overlays can be applied to describe two IMX258 sensors. Do not
combine a vendor camera overlay and a libcamera overlay on the same connector.
The device trees are listed in the machine configuration regardless of distro
features; selecting the profile additionally enables the required drivers.

On the current DUT, U-Boot reads the active kernel and device trees from the
FAT boot partition mounted at `/run/media/boot-mmcblk2p1`, rather than the root
filesystem's `/boot`. Retain the working boot files for rollback and power off
before changing camera modules.

## Adapter wiring

The sensor address is `0x10` on either bus. The Si5351 on I2C5 supplies a
24 MHz reference through output 0 for CSI1 and output 1 for CSI2. I2C5 must
therefore remain enabled for a CSI2-only configuration.

Each sensor uses four CSI lanes and RAW10. The endpoint lists 636 MHz and
321 MHz link frequencies to match the in-tree driver's 24 MHz PLL tables;
the vendor overlay's 1.2 GHz value must not be copied into this configuration.

The adapter switches select VANA 2.8 V, VDIG 1.2 V and VIF 1.8 V. Software
controls their common 3.3 V feed through GPIO8 (CSI1) or GPIO13 (CSI2).
The module reset/enable line is GPIO7 or GPIO12, respectively. It is expressed
as active-low `powerdown-gpios`, matching the in-tree driver's assert/deassert
sequence: low for reset, high to run. The regulators are managed by runtime
PM rather than forced permanently on.

## Driver selection and testing

The opt-in fragment enables `CONFIG_VIDEO_IMX258_LIBCAMERA=y`. Its in-tree
module is `imx258_libcamera.ko`, its I2C driver is `imx258-libcamera`, and the
libcamera overlays use `sony,imx258-pdaf-libcamera` for the PDAF module.
The media model stays `imx258`, selecting the existing sensor helper and
`imx258.yaml` tuning file.

VVCAM keeps its own `imx258.ko` and `imx219.ko` modules. Their ordinary Sony
compatibles select the vendor drivers in vendor overlays. Both driver families
can be installed and loaded; each sensor binds to the one selected by its
overlay. See [driver coexistence and migration](libcamera-driver-coexistence.md)
for upgrading a DUT that used the previous omission/diversion workaround.

```sh
modinfo -n imx258_libcamera
modinfo -n imx258
cam -l
cam -c 1 --capture=30 --stream width=1920,height=1080
```

The libcamera module resolves under `kernel/drivers/media/i2c/`; the vendor
module resolves under `updates/`. Select the desired camera reported by
`cam -l` when both are fitted.

For a Wayland preview:

```sh
export XDG_RUNTIME_DIR=/run/user/0
export WAYLAND_DISPLAY=wayland-0
gst-launch-1.0 -e libcamerasrc ! video/x-raw,width=1920,height=1080,format=NV12 ! queue ! waylandsink sync=false
```

Libcamera 0.6.0 already provides the IMX258 sensor helper and rkisp1 tuning.
That tuning was developed for another camera module, so lens shading and
colour quality may need calibration.

## Lens focus

Each overlay associates the sensor with a DW9714 actuator at address `0x0c`
on the same I2C bus through `lens-focus`. Its `vcc-supply` references the
adapter's switchable module power feed so the sensor and actuator share
ownership of that feed. No separate actuator shutdown GPIO is assumed.
`CONFIG_VIDEO_DW9714=m` explicitly enables the driver in the common kernel
fragment; the BSP packages it with the other kernel modules.

This adds the lens association and the V4L2 `focus_absolute` control. The
libcamera 0.6.0 rkisp1 pipeline/IPA does not implement autofocus or expose
`LensPosition`, so this device-tree change alone does not enable automatic
focusing. For manual testing, identify the DW9714 subdevice with `media-ctl -p`
and replace `N` below with its subdevice number:

```sh
v4l2-ctl -d /dev/v4l-subdevN --list-ctrls
v4l2-ctl -d /dev/v4l-subdevN --set-ctrl=focus_absolute=512
```

The actuator exposes positions from 0 to 1023. Lens movement and focus
calibration still require hardware testing.

## Startup diagnostics

The opt-in libcamera append makes the existing uniform 5x5 exposure metering
and grey-world AWB selection explicit in `imx258.yaml`. The supplied lens-shading
tables remain unchanged. Missing optional colour-temperature calibration stays
visible at INFO; no replacement calibration curve is invented.

Libcamera 0.6.0 has no characterized IMX258 control-delay entries. The BSP
retains the existing exposure/gain/vblank/hblank fallback of 2/1/2/2 frames and
reports this unverified status at INFO for IMX258. It does not fill the static
sensor properties with assumed measured values. Missing delays for other
sensors still warn, and malformed tuning still produces diagnostics. Measuring
the actual control delays and calibrating the modules remain separate work.

DUT verification: `cam -l` and a short dual-IMX258 GStreamer compositor test
(two 1920x1080 NV12 inputs, 1920x540 output at 15 fps, 30 output buffers)
completed without WARN/ERROR messages. The unverified delay notice remained
visible at INFO. BitBake package generation and package QA passed.
