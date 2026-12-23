# OV5647 with libcamera on MCM-iMX8Pv2

This integration routes OV5647 through the upstream CSIS → rkisp1 pipeline
on either CSI connector. Both libcamera overlays can be selected together,
or combined with another supported libcamera sensor on the other connector.
Full HD capture and repeated start/stop were verified on CSI1. Cold-boot
operation was confirmed separately on EB-EVCAMRPI J1/CSI1 and J2/CSI2.
Simultaneous capture and image-quality calibration remain unvalidated.

## Build and driver selection

Enable the existing feature in `conf/local.conf`:

```bitbake
require conf/distro/include/compulab-libcamera-imx.inc
```

The kernel source must contain the OV5647 libcamera changes. Export devtool
changes to the layer or publish them on the configured kernel source branch
before a normal build; a disabled workspace does not supply modified sources.
The kernel fragment enables:

```text
CONFIG_VIDEO_OV5647=m
CONFIG_VIDEO_OV5647_LIBCAMERA=y
```

This builds `ov5647_libcamera.ko`, with I2C name `ov5647-libcamera` and
compatible `ovti,ov5647-libcamera`. The media model stays `ov5647` so libcamera
can find its existing gain helper and sensor properties. The VVCAM
`ov5647.ko` retains `ovti,ov5647` and remains installed. No vendor module
removal or blacklist is needed. Do not add the ordinary compatible as a
fallback in a libcamera overlay.

The BSP-specific option also accepts the board's 24 MHz CLKO2 reference and
scales the standard 25 MHz tables' pixel rates accordingly. The 1920×1080
centre-crop mode has a nominal maximum of about 29.4 fps at 24 MHz. Additional
1296×972 binned and 640×480 modes remain available. The 2592×1944 mode is
excluded from this build because its input width exceeds the current
two-ISP graph's 2048-pixel limit; scaling the final output does not solve
that input constraint. Builds with the option disabled retain the ordinary
driver identity, 25 MHz requirement and full-resolution mode.

Libcamera patch 0008 installs `ipa/rkisp1/ov5647.yaml`, with uniform matrix
metering and grey-world AWB. It reuses the existing upstream RPi OV5647 black
level of 1024 in the 16-bit domain, rather than claiming a board measurement.
The existing gain conversion and control delays are retained. Colour,
lens-shading and control timing still require module-specific validation.

## Boot and wiring

Select `mcm-imx8pv2-libcamera-base.dtb` and one sensor overlay per connector:

| Connector | Overlay | I2C address | RESETB GPIO |
| --- | --- | --- | --- |
| CSI1 | `mcm-imx8pv2-ov5647-libcamera-csi1.dtbo` | 0x36 on Linux bus 4 (`&i2c5`) | `sbc_gpio 7`, active low |
| CSI2 | `mcm-imx8pv2-ov5647-libcamera-csi2.dtbo` | 0x36 on Linux bus 5 (`&i2c6`) | `sbc_gpio 12`, active low |

The working VVCAM baseline uses GPIO7 HIGH to release CSI1 reset, without
requesting GPIO6. The libcamera overlays follow that reset-only wiring:
do not add GPIO6/GPIO11 as `pwdn-gpios` on this setup. The driver holds
RESETB low for 20 ms with the clock running, then releases it high and waits
another 20 ms. I2C is configured at the working VVCAM rate of 400 kHz.

Matching GPIO levels alone did not give reliable startup. The libcamera
variant also follows VVCAM's STOP-separated SCCB reads, checks chip ID
0x5647 up to five times with 100 ms between attempts before initialization,
and skips legacy parallel output-enable/disable writes. Its probe does not
issue the old reset-before-identification sequence. The standard driver
variant retains its existing SCCB and identification paths.

RESETB follows the existing OV5647 adapter wiring, which differs from the
IMX219 adapter's enable wiring. The overlays assume the camera module's
regulators are supplied by the adapter and use the shared board-level CLKO2
pinctrl. They do not configure programmable sensor supply rails. Confirm
that the physical module and adapter match this wiring before testing.
Change camera modules with power off.

Both DTBOs are included in the machine payload regardless of distro
features. The feature controls driver and userspace inclusion. Retain board
HDMI/Ethernet overlays as needed, and select only one camera overlay per
connector. Do not mix a VVCAM camera overlay with this libcamera media graph.

On the DUT, install boot files on the active FAT partition
`/run/media/boot-mmcblk2p1`; rootfs `/boot` is not its active boot path.
When updating the kernel Image, rebuild and install external modules for
the same kernel release. Preserve the previous working boot files and
modules before deployment.

## Initial capture test

After selecting an OV5647 overlay and rebooting with the matching hardware:

```sh
cam -l
modinfo -n ov5647_libcamera
modinfo -n ov5647
```

Use the camera ID reported by `cam -l`. Expected CSI1 ID:

```sh
CAM=/base/soc@0/bus@30800000/i2c@30ad0000/ov5647_csi1@36
gst-launch-1.0 -e libcamerasrc camera-name="$CAM" \
  ! video/x-raw,format=NV12,width=1920,height=1080 \
  ! identity eos-after=61 ! fakesink sync=false
```

For CSI2 use the ID ending in
`i2c@30ae0000/ov5647_csi2@36`. Check that configuration selects the
`1920x1080-SBGGR10_1X10` sensor mode and capture reaches normal EOS. Leave
framerate unconstrained initially because the board reference clock gives
about 29.4 fps rather than exactly 30 fps.

Validate each connector individually, repeated start/stop, then simultaneous
capture with both cameras. Check CSIS and ISP error counters as well as
received buffers. Overlay merges and successful compilation do not establish
hardware capture, image quality, frame synchronization or sustained dual
throughput.

## Validation

The initial kernel, external modules and libcamera package builds passed
package QA. The final startup correction was compiled as a replacement
module against the DUT's existing matching kernel build. Earlier staged
packages predate that correction and must be regenerated before use.

The final overlays compile and apply to the shared libcamera base, both
separately and together. The sensor binding and merged sensor nodes pass
targeted schema validation; schema generation reports an existing missing
`leds` type in the common video-interface schema.

On CSI1, a Full HD NV12 pipeline completed 150 buffers with normal EOS.
After rebooting directly into libcamera with imx8-isp inactive, three
separate 90-buffer captures also completed normally. The ISP data_loss,
inform_size_error, outform_size_err and mipi_error counters remained zero.
Cold-boot operation was subsequently confirmed separately on J1 and J2.
This does not establish synchronized dual capture, sustained dual throughput
or calibrated image quality.
