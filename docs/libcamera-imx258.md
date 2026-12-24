# MCM-iMX8Pv2 IMX258 with libcamera

IMX258 uses the EB-EVCAMIQL adapter, the in-tree IMX258 driver, mainline
CSIS receiver, rkisp1 ISP and DW100 converter. Separate overlays select CSI1
(I2C5, CSIS0, ISP0) and CSI2 (I2C6, CSIS1, ISP1). The user verified capture
separately on both connectors. Simultaneous capture with contrast autofocus
has also been tested for 450 frames per camera at approximately 30 fps, and
the side-by-side compositor preview runs with autofocus on both cameras.
Long-duration capture and image quality still require validation. Both ISPs
share the DW100 converter.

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

The BSP libcamera patch adds contrast autofocus to the rkisp1 pipeline/IPA.
It uses the ISP's autofocus statistics from the central third of the sensor
image, scans the actuator range, then refines the sharpest region. It waits
for exposure at startup and for the lens to settle after each move. This is
contrast autofocus; the module's PDAF pixels are not used.

Manual mode remains the default. For continuous autofocus on CSI1:

```sh
export XDG_RUNTIME_DIR=/run/user/0
export WAYLAND_DISPLAY=wayland-0
gst-launch-1.0 -e libcamerasrc \
  camera-name=/base/soc@0/bus@30800000/i2c@30ad0000/imx258_csi1@10 \
  af-mode=continuous \
  ! video/x-raw,width=1920,height=1080,format=NV12 \
  ! queue leaky=downstream max-size-buffers=3 max-size-bytes=0 max-size-time=0 \
  ! waylandsink sync=false
```

For CSI2, use camera name
`/base/soc@0/bus@30800000/i2c@30ae0000/imx258_csi2@10`.
Each camera has an independent autofocus state. Set `af-mode=continuous` on
both `libcamerasrc` elements in a dual-camera pipeline.

The [preview helper](scripts/imx258-autofocus-preview.sh) accepts `1`, `2`,
or `both`. The dual preview uses 960x540 inputs and a 1920x1080 side-by-side
canvas, preserving each camera's aspect ratio.

The first scan takes several seconds and can visibly blur the preview while
it searches. Continuous mode monitors contrast after the scan and refocuses
when it changes persistently. A dark or featureless scene may not provide
enough contrast for a focus lock. Autofocus requires a processed ISP stream;
it is disabled for RAW-only capture.

The current DUT's RAW graph needs `cam -o rot180` (native mounting
orientation). A RAW `-o rot0` request fails with `Broken pipe` in both the
pre-autofocus and updated packages; this is a separate RAW orientation issue.
Processed previews use the existing working orientation path.

The request API also supports `AfModeAuto` with `AfTriggerStart` and
`AfTriggerCancel`. Metadata reports `AfStateIdle`, `AfStateScanning`,
`AfStateFocused` or `AfStateFailed`. For a single triggered scan using `cam`,
create this capture script:

```yaml
frames:
  - 0:
      AfMode: 1
  - 30:
      AfTrigger: 0
```

Run `cam -c CAMERA_ID -s width=1920,height=1080,pixelformat=NV12
--script=focus.yaml --metadata --capture=600`, replacing `CAMERA_ID` with the
full camera name. `LIBCAMERA_LOG_LEVELS=RkISP1Af:DEBUG` enables lens-position
and sharpness logs. The tuning profile exposes `coarse-step`, `fine-step`,
`settle-frames` and `samples` parameters for further module-specific tuning.

For manual testing, keep a preview running with `af-mode=manual`, identify
the correct lens by its I2C bus, then set its V4L2 control:

```sh
for n in /sys/class/video4linux/v4l-subdev*/name; do
    case "$(cat "$n")" in
        "dw9714 4-000c") lens=/dev/$(basename "${n%/name}");;
    esac
done
v4l2-ctl -d "$lens" --list-ctrls
v4l2-ctl -d "$lens" --set-ctrl=focus_absolute=256
```

Use `dw9714 5-000c` for CSI2. Subdevice numbers can change between boots.
Keeping the preview open also keeps the lens powered; otherwise closing the
last lens subdevice handle can park it at position zero. Actuator codes span
0 to 1023. No measured DAC-to-dioptre mapping is available, so this patch does
not expose `LensPosition` with misleading distance units.

A registered `dw9714` subdevice alone does not confirm that the actuator
responds: this driver has no chip-ID check during probe.

### EB-EVCAMIQL autofocus power

The IMX258 PDAF module drawing specifies 2.8 V on connector pin 4 (`AF_VDD`).
On the EB-EVCAMIQL revision 1.0 schematic, that pin is shared with `XMASTER`
and has a hardware supply selector independent of the sensor supplies:

| Connector | Selector | Position 1 | Position 2 |
| --- | --- | --- | --- |
| CAM1 / CSI1 | SW1 | ON: AF_VDD, 2.8 V | OFF: disconnect DOVDD |
| CAM2 / CSI2 | SW5 | ON: AF_VDD, 2.8 V | OFF: disconnect DOVDD |

Power the board off before changing these switches. Do not enable both
positions together: they connect different supply rails to the same pin.
The device tree cannot change this selection. These settings apply to the
IMX258 autofocus module, not to cameras that use this pin as `XMASTER`.

If focus writes fail with `Input/output error` or the kernel reports
`dw9714_vcm_resume I2C failure: -5`, first verify the selector settings,
2.8 V at the module's AF_VDD pin, and the actual actuator model/address.
A working sensor at `0x10` does not prove that the lens at `0x0c` is powered.
Verify manual focus movement before testing an autofocus algorithm; do not
change actuator compatibles merely to suppress these errors.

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
