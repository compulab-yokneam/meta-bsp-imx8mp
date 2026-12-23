# AR0830 with libcamera on MCM-iMX8Pv2

This integration adds the RGB AR0830 on EB-EVCAMIQL to the existing
CSIS → rkisp1 libcamera pipeline. It provides CSI1 and CSI2 overlays and
advertises a 1920×1080 linear RAW10 sensor centre crop. Individual and
simultaneous AR0830 frame capture have been tested on CSI1 and CSI2.

## Build

Requires linux-compulab `60e163fb3559` or a later revision containing the
AR0830 libcamera driver and overlays.

Enable the existing feature through `conf/local.conf`:

```bitbake
require conf/distro/include/compulab-libcamera-imx.inc
```

The kernel's `libcamera-imx.config` enables `CONFIG_VIDEO_AR0830_LIBCAMERA=m`.
The machine payload includes both new DTBOs regardless of distro features;
the feature enables the driver and libcamera userspace integration.
The libcamera 0.6.0 append applies patch 0006, adding the `ar0830` gain helper,
static pixel size/test-pattern mappings and the installed rkisp1 tuning file.
Patch 0007 makes the accepted uncalibrated fallbacks explicit at INFO.
Existing IMX219, IMX258 and IMX477 support remains available.

Build the kernel and libcamera packages with the normal BSP environment.
When sources are modified through devtool, finish/export the kernel changes
to the layer or publish them on the configured kernel source branch before
building without the workspace override. New source files in a disabled
devtool workspace are not automatically included in a normal Yocto build.

## Boot and wiring

Use `mcm-imx8pv2-libcamera-base.dtb`, then select one sensor overlay per port:

| Port | Overlay | Reference clock | CSI link frequency |
| --- | --- | --- | --- |
| CSI1 | `mcm-imx8pv2-ar0830-libcamera-csi1.dtbo` | 20 MHz | 300 MHz |
| CSI2 | `mcm-imx8pv2-ar0830-libcamera-csi2.dtbo` | 16.666667 MHz | 250 MHz |

Both overlays can be applied together, or an AR0830 overlay can be combined
with an existing libcamera sensor overlay on the other port. Retain the
board's HDMI/Ethernet overlays as needed. Do not select a VVCAM camera overlay
on the same port. On this DUT, the active Image and DT files belong on
`/run/media/boot-mmcblk2p1`, not the root filesystem's inactive `/boot`.

Use the same EB-EVCAMIQL voltage switches as the working AR0830 VVCAM setup:
2.8 V analog, 1.5 V digital and 1.8 V I/O adapter rails. The IMX258 digital
rail setting is different. Change sensors and voltage switches with power off.
CSI2 retains its lower clock to respect the CAM2 receiver pixel-clock limit.

The separate `ar0830_libcamera.ko` binds `onnn,ar0830-libcamera`, while the
existing VVCAM `ar0830.ko` continues to bind `onsemi,ar0830`. Both packages
can remain installed. The media entity deliberately stays `ar0830` so that
libcamera can select its helper and tuning. No VVCAM recipe/module removal
is needed.

## Capture

First run `cam -l` and use the reported camera IDs. Expected IDs are:

```sh
CAM1=/base/soc@0/bus@30800000/i2c@30ad0000/ar0830_csi1@36
CAM2=/base/soc@0/bus@30800000/i2c@30ae0000/ar0830_csi2@36
```

For simultaneous capture, request **1920×1080 sensor output**. The 1080p mode
is a real centre crop without binning; the ISP cannot safely receive two 4K
inputs merely because the final output is scaled down. The current libcamera
driver does not advertise 4K, which stalls in this two-ISP graph. Sensor mode
selection must be checked in the libcamera configuration log
(`1920x1080-SGRBG10_1X10`).

A side-by-side preview, once both ports have been validated individually:

```sh
export XDG_RUNTIME_DIR=/run/user/0 WAYLAND_DISPLAY=wayland-0
CAM1=/base/soc@0/bus@30800000/i2c@30ad0000/ar0830_csi1@36
CAM2=/base/soc@0/bus@30800000/i2c@30ae0000/ar0830_csi2@36
gst-launch-1.0 -e compositor name=mix background=black \
  sink_0::xpos=0 sink_0::width=960 sink_0::height=540 \
  sink_1::xpos=960 sink_1::width=960 sink_1::height=540 \
  ! video/x-raw,format=NV12,width=1920,height=540,framerate=15/1 \
  ! waylandsink sync=false \
  libcamerasrc camera-name="$CAM1" \
  ! video/x-raw,format=NV12,width=1920,height=1080 \
  ! queue leaky=downstream max-size-buffers=3 max-size-bytes=0 max-size-time=0 \
  ! mix.sink_0 \
  libcamerasrc camera-name="$CAM2" \
  ! video/x-raw,format=NV12,width=1920,height=1080 \
  ! queue leaky=downstream max-size-buffers=3 max-size-bytes=0 max-size-time=0 \
  ! mix.sink_1
```

The compositor output rate does not synchronize the two sensors or force
their native capture rates. CSI1 and CSI2 nominal maxima are about 30 and
25 fps, respectively, in the 1080p mode. The independent OP PLL multiplier
is reduced to 120 to fit the default 250 MHz CSIS wrap clock; this prevents
truncated frames and ISP input-size errors. Only the working 1080p crop is
enumerated, so an uncapped GStreamer source cannot automatically select the
non-working 4K mode.

## Initial limitations

This is an uncalibrated linear RGB baseline. The gain helper matches the
standard driver's coarse 3 dB analogue control, not the vendor combined gain
code. It includes grey-world AWB and explicit uniform matrix metering.
Black levels, colour/lens shading and frame application delays have not been
measured. The AR0830 baseline explicitly accepts the existing black-level
and timing fallbacks and reports their unverified status at INFO. HDR,
RGB-IR and monochrome variants are not implemented.

Before deployment, rebuild the complete kernel and its installed external
modules for the new kernel release. Do not install a module compiled for the
older running kernel or overwrite the currently working sensor overlays
without a corresponding hardware change. Validate sensor ID, media links,
individual capture, repeated start/stop and simultaneous 1080p capture before
claiming runtime support.

## Build verification

The complete kernel, in-tree modules, VVCAM/GPU/cryptodev/uiodma external
modules and libcamera packages were built and passed package QA. The staged
release is `6.18.20-compulab-5.0-g7ae70b98b3f1-dirty`: kernel baseline
`7ae70b98b3f1` plus the AR0830 source changes subsequently committed as
`60e163fb3559`. All 847 packaged modules report this pre-commit release,
and the packaged Image matches the staged Image.
The 27 runtime packages and boot files are collected in the build directory's
`ar0830-libcamera-build/` folder, with source patches and verification logs.

Sixteen standalone, dual and mixed-sensor overlay merges passed endpoint,
clock, supply and GPIO checks, including both overlay application orders.
The AR0830 binding and final dual-overlay sensor nodes passed targeted schema
validation. Global schema generation still reports unrelated existing BSP
binding errors; those files were not changed. Kernel style checks and a
separate cross-compile with extra warnings also passed.

A combined extracted package tree resolves ordinary AR0830/IMX219/IMX258
compatibles to VVCAM and the libcamera variants to the separate in-tree
modules. The DUT was updated with the matching Image, modules and device
trees before the runtime capture checks described below.

Layer checks with `libcamera-imx` enabled and disabled also confirmed that
the driver fragment and helper patch are opt-in, all eight libcamera DTBOs
remain in the machine payload, and the original VVCAM source/install rules
are retained.

## Runtime capture fix (2026-12-23)

The initial driver could enumerate the sensors but fail to start capture.
`pm_runtime_get_if_in_use()` returns a positive success value; passing it
to CCI as the error accumulator skipped control writes. Resetting the
accumulator to zero fixes that stream-start failure.

The initial OP PLL multiplier of 150 also made CSI1 transmit RAW10 bursts
at 300 Mpixel/s into a CSIS wrap clock of 250 MHz. This caused truncated
frames, early frame-end events and ISP input-size errors. The multiplier is
now 120, giving 240 / 200 Mpixel/s on CSI1 / CSI2 while retaining the VT
clock and the 30 / 25 fps 1080p frame timings. The DT link frequencies are
updated to 300 / 250 MHz accordingly. The driver enumerates only the
working 1080p sensor crop so default negotiation cannot select a 4K mode
that stalls in the current two-ISP graph.

Individual tests received 60 1080p NV12 buffers from each camera, and dual
capture received 150 buffers per camera with normal EOS. CSI CRC, FIFO,
frame-size and early-frame-end counters, and ISP input-size/data-loss
counters stayed at zero after the clock fix. Some sequence numbers were
skipped around stream startup/teardown; these tests do not establish
lossless capture or hardware frame synchronization. Black-level and
control-delay values remain unmeasured; their accepted fallbacks are now
reported explicitly at INFO.

## Uncalibrated startup diagnostics

Patch 0007 keeps the current fallback values unchanged: black level 4096
on all channels in the 16-bit domain, and exposure/gain/vblank/hblank
delays of 2/1/2/2 frames. These values are not measurements. The AR0830
sensor helper still has no known black level, and static sensor delays
remain unpopulated.

The AR0830 `BlackLevelCorrection` block opts into
`allow-uncalibrated: true`, which reports the accepted fallback at INFO
when no per-channel black-level keys are supplied. Profiles without this
opt-in retain the existing warning, as do explicit channel configurations,
including malformed ones. Unknown sensor-delay diagnostics for other
models are unchanged. No global log-level override is installed.

Replace these fallbacks with measured calibration and characterized delays
when that data becomes available. Camera enumeration and streaming checks
verify the diagnostic policy and unchanged fallback values; they do not
characterize the sensor's physical black level or control delays.
