# IMX662 libcamera bring-up on MCM-iMX8Pv2

Initial support targets IQL-IMX662/FF on EB-EVCAMIQL, on CAM1, CAM2 or both.
The supplied [driver series](https://lwn.net/Articles/1062834/) and
[IQL module description](https://www.imagequalitylabs.com/digital-camera-modules/sony-starvis-2-imx662-2mp-ff-digital-camera-module)
identify **IMX662**. This does not establish support for the distinct IMX622.
The BSP driver checks the factory ID at 0x4d1c (masked value 0x296)
during probe.

Enable `libcamera-imx` using `conf/distro/include/compulab-libcamera-imx.inc`.
The kernel fragment enables `CONFIG_VIDEO_IMX662=m`; the machine payload
includes these overlays independently of distro features:

- `compulab/mcm-imx8pv2-imx662-libcamera-csi1.dtbo` — EB-EVCAMIQL CAM1.
- `compulab/mcm-imx8pv2-imx662-libcamera-csi2.dtbo` — EB-EVCAMIQL CAM2.

Apply either overlay, or both, to `mcm-imx8pv2-libcamera-base.dtb`. Use a
kernel source revision containing the matching driver and overlays. Select
one sensor overlay per CSI interface and use the upstream CSIS/rkisp1
libcamera graph. Install the matching kernel modules and libcamera packages.

Both interfaces use four CSI-2 lanes, a 297 MHz link and a 37.125 MHz clock
from separate Si5351 outputs. CAM1 power/reset are `sbc_gpio 8/7`; CAM2 uses
`13/12`. Reset is active low. The Si5351 is on CSI1 I2C at `0x60`, so this
bus remains enabled for CAM2-only operation. Sensor addresses are `0x1a`,
on Linux I2C buses 4 and 5 respectively.

The initial mode is 1920x1080 RAW12 at a default 30 fps on either port.
The driver exposes the reviewed 222.75 MHz timing pixel rate, corrects
HBLANK-to-HMAX units and keeps low conversion gain selected to avoid an
unmodelled gain discontinuity. HDR and arbitrary sensor cropping are not
exposed. Simultaneous NV12 capture on the DUT completed 150 frames per
camera at approximately 30 fps. Individually, both cameras delivered about
59.8 fps to a non-display sink with a `59/1` request and a fixed 10 ms
exposure. Requesting `60/1` currently fails caps negotiation; automatic
exposure can also reduce the actual frame rate in low light. Reliable
high-rate dual preview has not been established.

Nominal rails are AVDD 3.3 V, DVDD 1.1 V and OVDD 1.8 V. The device tree
cannot change adapter voltage switches. The available EB-EVCAMIQL Rev 1.0
schematic has a 1.2 V minimum DVDD; confirm actual board revision, module
regulation and measured rails before use. The kernel's
`arch/arm64/boot/dts/compulab/README.imx662-libcamera` documents the wiring
and source provenance.

The libcamera patch adds the 0.3 dB gain model, 2.9 um pixel pitch and a
matrix-metering/grey-world-AWB baseline. Colour, black level, lens shading
and sensor delays have not been measured. The profile explicitly accepts
the existing black-level fallback; unverified sensor delays remain visible
at Info level. These are bring-up defaults rather than calibrated tuning.

After installing and booting matching artifacts, list the camera IDs with
`cam -l`. Expected paths are:

```sh
CAM1=/base/soc@0/bus@30800000/i2c@30ad0000/imx662_csi1@1a
CAM2=/base/soc@0/bus@30800000/i2c@30ae0000/imx662_csi2@1a
```

Start with a bounded capture without a display:

```sh
cam -c "$CAM1" -s width=1920,height=1080,pixelformat=NV12 --capture=60
cam -c "$CAM2" -s width=1920,height=1080,pixelformat=NV12 --capture=60
```

Once individual capture works, test both:

```sh
cam -c "$CAM1" -s width=1920,height=1080,pixelformat=NV12 --capture=60 \
    -c "$CAM2" -s width=1920,height=1080,pixelformat=NV12 --capture=60
```

Wayland preview for either camera (substitute `$CAM2` as needed):

```sh
export XDG_RUNTIME_DIR=/run/user/0 WAYLAND_DISPLAY=wayland-0
gst-launch-1.0 -e libcamerasrc camera-name="$CAM1" \
  ! video/x-raw,format=NV12,width=1920,height=1080,framerate=30/1 \
  ! queue ! waylandsink sync=false
```

## Full HD side-by-side preview

Use a 1920x1080 composite at 30 fps, with two 960x540 camera outputs.
The sensor still reads its 1920x1080 window; libcamera scales the delivered
images before composition. Each image keeps its aspect ratio and is
centred vertically with black bars. A 10 ms fixed exposure limits motion
blur, with automatic gain remaining available.

```sh
export XDG_RUNTIME_DIR=/run/user/0 WAYLAND_DISPLAY=wayland-0
gst-launch-1.0 -e \
  imxcompositor_g2d name=mix background=4278190080 \
    sink_0::xpos=0 sink_0::width=960 sink_0::height=1080 sink_0::keep-ratio=true \
    sink_1::xpos=960 sink_1::width=960 sink_1::height=1080 sink_1::keep-ratio=true \
  ! video/x-raw,format=RGBx,width=1920,height=1080,framerate=30/1 \
  ! waylandsink sync=false \
  libcamerasrc camera-name="$CAM1" exposure-time-mode=manual exposure-time=10000 \
  ! video/x-raw,format=NV12,width=960,height=540,framerate=30/1 \
  ! queue leaky=downstream max-size-buffers=1 max-size-bytes=0 max-size-time=0 \
  ! mix.sink_0 \
  libcamerasrc camera-name="$CAM2" exposure-time-mode=manual exposure-time=10000 \
  ! video/x-raw,format=NV12,width=960,height=540,framerate=30/1 \
  ! queue leaky=downstream max-size-buffers=1 max-size-bytes=0 max-size-time=0 \
  ! mix.sink_1
```

The DUT displayed approximately 30.3 fps with this pipeline. Sending two
1920x1080 camera outputs through the compositor delivered far fewer fresh
camera frames, even when the compositor's own FPS counter stayed high by
repeating images. Reducing only the final canvas size was insufficient.
Requesting smaller libcamera outputs and keeping only one queued frame
improved fresh-frame delivery. Compositor output FPS alone does not measure
the rate of new images from each camera.

DUT validation includes individual capture, simultaneous 150-frame NV12
captures per camera at approximately 30 fps, and a dual GStreamer JPEG
capture. Saved images from both sensors were inspected without overlapping
rows or tiles. The initial ID check was corrected to leave standby before
waiting for the factory identification registers. Cold power-cycle testing
and calibration remain outstanding.
