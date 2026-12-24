# IQL-IMX678/FF with libcamera

This integration targets the IQL-IMX678/FF colour camera on EB-EVCAMIQL,
connected to MCM-iMX8Pv2 / SBC-MCM8PV2. It uses the upstream IMX678 driver
backported from Linux v7.3.10 with a BSP 1080p window mode and the upstream
CSIS/rkisp1 media pipeline.
It does not use an e-con MCU or VVCAM sensor driver.

## Hardware requirements

The overlays expect direct sensor access at I2C address `0x1a`, four data
lanes, active-low reset, and a 37.125 MHz clock from the adapter's Si5351.
CSI1 uses a 445.5 MHz CSI-2 link (891 Mbit/s per lane); CSI2 uses a 360 MHz
link (720 Mbit/s per lane). The driver outputs linear RAW12; HDR and module
calibration are outside this baseline.

CSI1 uses a 400 MHz CSIS wrap clock. Its default 250 MHz rate cannot drain
297 Mpixel/s RAW12 bursts and causes FIFO-overflow/truncated-frame errors.
CAM2 has a 277 MHz clock-driver ceiling: a 400 MHz request actually yields
266.7 MHz with the selected PLL. Its lower link rate reduces RAW12 bursts
to 240 Mpixel/s and fixes wrapped/overlapping images. Both overlays set the
shared PHY reference to 24 MHz and keep the receiver's legacy
`clock-frequency` property consistent with its assigned rate.

| Function | CSI1 / CAM1 | CSI2 / CAM2 |
| --- | --- | --- |
| Sensor controller | I2C5, normally Linux adapter 4 | I2C6, normally Linux adapter 5 |
| Power enable | `sbc_gpio 8` | `sbc_gpio 13` |
| Active-low reset | `sbc_gpio 7` | `sbc_gpio 12` |
| Clock output | Si5351 CLK0 | Si5351 CLK1 |
| CSIS wrap clock | 400 MHz | 266.666667 MHz |
| Nominal full-array frame rate | 30 fps | 25 fps |

The clock generator is controlled over CSI1 I2C at `0x60`, including a
CAM2-only setup. Retain the adapter's CSI1 I2C routing to this device.

IMX678 specifies nominal AVDD 3.3 V, DVDD 1.1 V and OVDD 1.8 V supplies.
See the [upstream binding](https://github.com/gregkh/linux/blob/v7.3.10/Documentation/devicetree/bindings/media/i2c/sony,imx678.yaml).
The fixed-regulator nodes describe these rails; they cannot set physical
adapter voltages. In the available EB-EVCAMIQL Rev 1.0 schematic, CAM1
DVDD's 60k upper resistor and 75k || 300k lower resistors give 1.2 V at the
RY1303's 0.6 V feedback reference with selection switches open. Closing
those switches increases the voltage; the schematic does not show a
1.1 V setting. Confirm the actual adapter revision, measured rails and
any module-side regulation before powering this assembly. Do not reuse
another sensor's voltage-switch settings without checking them.

## Yocto and boot configuration

Enable the existing libcamera distribution feature in `conf/local.conf`:

```bitbake
require conf/distro/include/compulab-libcamera-imx.inc
```

The kernel fragment `libcamera-imx.config` enables `CONFIG_VIDEO_IMX678=m`.
The MCM-iMX8Pv2 machine payload includes both sensor overlays regardless
of distribution features. The kernel source selected by the recipe must
contain the IMX678 changes; publish them or use a local source override.

Use `mcm-imx8pv2-libcamera-base.dtb` with either:

- `mcm-imx8pv2-imx678-libcamera-csi1.dtbo`
- `mcm-imx8pv2-imx678-libcamera-csi2.dtbo`

Both overlays can be applied to describe a two-sensor assembly. Their shared
clock phandle remains in the base tree. Each CSI port accepts one sensor
overlay; remove competing sensor overlays and the legacy VVCAM graph.
Keep other carrier feature overlays required for Ethernet or the display.
Install a matching kernel, modules, base DTB and overlays before testing.

## Image rotation

Both IMX678 CSI overlays default to `rotation = <180>`. Libcamera uses this
mounting correction to rotate its default image by 180 degrees through the
sensor's horizontal and vertical flips. The matching kernel driver reports
the flipped Bayer order so that the ISP still demosaics the image correctly.
Monochrome output stays Y12. Orientation changes require a stopped stream.

To disable the default correction for a port, change `rotation = <180>` to
`rotation = <0>` in its IMX678 sensor node, then rebuild and install that
overlay. The ports can be configured independently. Use the updated sensor
module together with the updated overlays.

The `cam` application also exposes a per-configuration orientation option:
with these overlays, `--orientation=rot0` applies the default 180-degree
correction, while `--orientation=rot180` leaves the native readout unrotated.
For example, substitute the camera ID reported by `cam -l`:

```sh
cam -c "<camera-id>" --orientation=rot0 \
    -s width=1920,height=1080,pixelformat=NV12 --capture=60
cam -c "<camera-id>" --orientation=rot180 \
    -s width=1920,height=1080,pixelformat=NV12 --capture=60
```

Direct V4L2 applications must apply the flips themselves; the device-tree
rotation control describes the required correction and does not rotate raw
capture automatically. No libcamera recipe or tuning change is required.
DUT validation confirms 180-degree rotation on both IMX678 ports through
before/after JPEG captures. Both flip controls are 1 and the raw format is
BGGR12 during default capture. The `rot180` application override sets both
flips to 0, and subsequent default capture restores the rotation.
Simultaneous 1080p capture retains approximately 30 fps on CSI1 and 25 fps
on CSI2. Colour and timing tuning remain uncalibrated. The IMX662 driver
and overlays are unchanged.

## Libcamera profile

The libcamera bbappend installs `imx678.yaml` for rkisp1 and adds the sensor's
0.3 dB analogue gain helper, 2 um pixel size and test-pattern mapping.
The baseline uses matrix metering and grey-world AWB. Black-level and sensor
delay fallbacks remain explicitly uncalibrated and are reported at Info
level. This profile enables bring-up; it is not measured colour, lens,
black-level or timing calibration for the IQL module.

After confirming hardware power and boot configuration:

```sh
cam -l
# Substitute the exact camera ID reported above.
timeout 10s gst-launch-1.0 -v libcamerasrc camera-name="<camera-id>" \
    ! video/x-raw,width=1920,height=1080 ! fakesink sync=false
```

For dual capture, request 1920x1080 on each camera. The sensor driver now
offers that real window as well as the original 3856x2180 mode. Libcamera
selects the 1080p window for a Full HD request; the centre crop starts at
native coordinates (968,568), or (968,548) relative to the effective area.
This narrows the field of view and does not use binning. It prevents the
dual-ISP overlap that still occurs if both sensors send 3856-pixel-wide
frames and the ISP only scales their outputs later. Use full-array mode
for single-camera operation only.

When switching from the 1080p window to full-array mode, the first stream
can retain stale timing and run at about 20.15 / 16.8 fps. Restart the
full-array stream once to obtain 30 / 25 fps. A brief full-array warm-up
capture before the preview is a workaround; the underlying mode-switch
timing issue remains unresolved.

Simultaneous capture was tested with 300 CSI1 frames at approximately
30 fps and 250 CSI2 frames at 25 fps. Images from both streams were checked
for overlap. Use the reported frame timing when requesting frame rates;
the two streams are not hardware synchronized. Calibration and broader
hardware validation remain separate from these capture checks.
