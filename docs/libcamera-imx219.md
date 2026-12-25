# MCM-iMX8Pv2 IMX219 with libcamera

This opt-in configuration uses the upstream IMX219 sensor driver, mainline
CSIS receiver, rkisp1 ISP and DW100 scaler on MCM-iMX8Pv2 with EB-EVCAMRPI.
It follows the working CSI1 IMX477 libcamera route and also provides a CSI2
overlay routed through ISP1. Capture has been exercised on both interfaces.
The first-start frame-timing fix below addresses the CSI2 frame drops seen
with libcamera 0.6.0. Concurrent streaming with IMX219 remains unvalidated.

## Build

In `conf/local.conf`, enable the common sensor configuration:

```bitbake
require conf/distro/include/compulab-libcamera-imx.inc
```

The common include enables the libcamera stack and FCQueue backport, selects
the in-tree kernel fragment through the `libcamera-imx` distro feature, and
installs `kernel-modules`, which contains the in-tree sensor drivers. The existing
`libcamera-imx-config` package supplies the shared VVCAM blacklists and
ISP-service condition based on `/chosen/compulab,libcamera`.

```sh
bitbake virtual/kernel kernel-module-isp-vvcam libcamera libcamera-imx-config
```

An image built with this include packages the same runtime configuration and
libcamera GStreamer plugin as the IMX477 trial. Deploy the matching kernel and
modules, then load `mcm-imx8pv2-libcamera-base.dtb` and apply the required
board/display overlays followed by `mcm-imx8pv2-imx219-libcamera-csi1.dtbo`. On the current
DUT U-Boot loads the kernel and DTB from the FAT boot partition mounted at
`/run/media/boot-mmcblk2p1`; copying only into the root filesystem's `/boot`
directory does not update that boot path. Keep the working IMX477 files for
rollback, and power off before exchanging camera modules.

## Driver selection

The opt-in kernel fragment enables `CONFIG_VIDEO_IMX219_LIBCAMERA=y` and
`CONFIG_VIDEO_IMX258_LIBCAMERA=y`. The in-tree drivers are then built as
`imx219_libcamera.ko` and `imx258_libcamera.ko`, with I2C driver names
`imx219-libcamera` and `imx258-libcamera`. The media sensor models remain
`imx219` and `imx258` so existing libcamera helpers and tuning files work.

VVCAM retains its `imx219.ko` and `imx258.ko` modules in `updates/`. Both
families can be installed and loaded without module or driver-name conflicts.
The libcamera overlays use only `sony,imx219-libcamera` or
`sony,imx258-pdaf-libcamera` in the supplied PDAF overlays. Vendor overlays
retain their ordinary Sony compatibles.
Do not add an ordinary compatible as a fallback to the libcamera overlay.

```sh
modinfo -n imx219_libcamera
modinfo -n imx219
readlink /sys/bus/i2c/devices/4-0010/driver
```

The first module resolves under `kernel/drivers/media/i2c/`, the second under
`updates/`. Adjust the I2C device to `5-0010` for CSI2. A libcamera IMX219
sensor binds to `/sys/bus/i2c/drivers/imx219-libcamera/`. Match the kernel
options, modules and new overlays when upgrading; see
[driver coexistence and migration](libcamera-driver-coexistence.md).

## Wiring and media graph

The sensor is on I2C5 at address `0x10`, with a 24 MHz CLKO2 reference clock,
two CSI-2 lanes `<1 2>`, and 456 MHz link frequency. The previous vendor overlay's
500 MHz frequency is incompatible with the upstream two-lane driver.
EB-EVCAMRPI routes GPIO6 (CSI1_PWR_DWN) to the module enable/XCLR; this driver
uses an active-high enable through its `reset-gpios` property. The module's
fixed rails are represented as VANA 2.8 V, VDIG 1.8 V and VDDL 1.2 V, fed from
the adapter's 3.3 V supply. VANA also controls GPIO7 (CSI1) or GPIO12 (CSI2),
active high, independently of the GPIO6/11 reset/enable lines.

The external CSIS pixel link enters ISP0 port 1 as a parallel bus. The ISP is
clocked at 400 MHz. The driver control callback caches values before runtime PM
is enabled and only drops a PM reference after successfully acquiring one.

## Capture and preview

After connecting the sensor and booting the IMX219 libcamera tree:

```sh
cam --list
media-ctl -p
cam -c 1 --stream role=video,width=1920,height=1080,pixelformat=NV12 --capture=30
export XDG_RUNTIME_DIR=/run/user/0
export WAYLAND_DISPLAY=wayland-0
gst-launch-1.0 -e libcamerasrc \
    ! video/x-raw,width=1920,height=1080,format=NV12 \
    ! queue max-size-buffers=3 max-size-bytes=0 max-size-time=0 leaky=downstream \
    ! waylandsink sync=false
```

Select the camera index from `cam --list` and the display environment for the
active compositor. Libcamera 0.6.0 already contains IMX219 gain-helper and sensor
property entries. Sensor/lens-specific rkisp1 tuning is still required for
production image quality; Raspberry Pi IPA JSON is not an rkisp1 tuning file.

## Earlier validation

The opt-in kernel, VVCAM, libcamera and runtime-configuration build completed
successfully (6,094 tasks). The applied kernel patch matches the workspace
sources, and the compiled DTB was checked for the sensor address, supplies,
enable GPIO, clocks, lanes and reciprocal CSIS/ISP endpoints. The packaged
`kernel-modules` contained the upstream IMX219 driver; that historical build
omitted the vendor module. The current coexistence scheme retains the vendor
package and gives the in-tree driver its own module name.

CSI1 IMX219 probe, capture and Wayland preview were subsequently verified on
the DUT after correcting the control-write error accumulator described below.
CSI2 capture was subsequently exercised with the coexistence build; earlier
runs showed frame drops and the rkisp1 IRQ-delay warning. See the first-start
frame-timing fix below. Concurrent IMX219 streaming remains unvalidated.

### Hardware follow-up: control-write error accumulator

The first DUT test exposed a control callback bug in the runtime-PM guard.
`pm_runtime_get_if_in_use()` returns a positive value on success, while CCI
register helpers expect the error accumulator to start at zero. Reset `ret`
to zero after acquiring the PM reference; otherwise the helpers skip writes,
stream startup unwinds and the sensor powers down without producing frames.

The corrected IMX219 module was built against the running
`6.18.20-compulab-5.0-gd794419e6645` artifacts and installed on the DUT. Capture
now produces valid images and the user confirmed the Wayland preview works.
A 30-frame capture with per-request `FrameDurationLimits: [66666, 66666]`
completed at approximately 15 fps. Unconstrained capture showed substantial
frame loss. Those timing observations predate the first-start correction
below; the 0.6.0 rkisp1 handler also ignores startup frame-duration controls.

That earlier staging directory included `hotfix/imx219.ko` because its base
package predated the fix. Current kernel builds include the correction and
package `imx219_libcamera.ko`; do not apply that obsolete ordinary-name hotfix
to a coexistence installation.

### Hardware follow-up: first-start frame timing

With libcamera 0.6.0, a 1920x1080 NV12 capture requesting 30 fps could run at
approximately 1.59 fps on its first invocation after reboot, while subsequent
invocations reached 30 fps. The rkisp1 IPA retained the sensor information
from camera discovery when configuring a different sensor mode. AGC then
used the initial full-resolution height with the newly configured line
duration to calculate vertical blanking, producing incorrect frame timing.

`0014-rkisp1-refresh-sensor-info-on-configure.patch` refreshes that shared
sensor information on every configuration. Rebuild and install `libcamera`
and `libcamera-gst`; this correction requires no sensor-driver or overlay
change. To verify first-start behavior, reboot and make the IMX219 capture
the first camera stream after boot, using explicit 1920x1080 NV12 and 30 fps
caps. A short second invocation alone does not exercise the original failure.

DUT validation with IMX477 on CSI1 and IMX219 on CSI2: the first CSI2 stream
after each of two reboots completed 180 frames at approximately 30.08 fps,
without the rkisp1 IRQ-delay warning. An individual CSI1 1080p capture also
completed normally. A subsequent 900-frame CSI2 capture sustained
approximately 30 fps without the warning. These tests used the original
kernel modules; the fix is entirely in libcamera.

## In-tree kernel configuration

Use `linux-compulab` commit `7ae70b98b3f1` or a later revision containing the
coexistence changes. It includes the shared base, all six sensor overlays,
runtime-PM fixes and `arch/arm64/configs/libcamera-imx.config`, including the
separate IMX219/IMX258 driver identities. The recipe follows
`linux-compulab_v6.18.20` through `AUTOREV`: make the commit available on that
branch or enable the devtool workspace before building. The opt-in include
does not apply an exported kernel patch or fetch duplicate kernel fragments.

The common include appends `libcamera-imx` to `DISTRO_FEATURES`.
`recipes-kernel/linux/compulab/6.x.y/imx8mp.inc` then appends
`libcamera-imx.config` to `KERNEL_FEATURES`. The `kernel-yocto` class finds it
under `${S}/arch/arm64/configs` and merges it with the board defconfig during
kernel configuration. It enables the media controller, subdevice API, CSIS,
rkisp1, DW100, IMX219, IMX258 and IMX477 support.

The distro feature selects the kernel fragment and, for libcamera 0.6.0,
the recipe-local pipelines, GStreamer option and FCQueue patch. The common
include pins that version and installs the runtime packages. The VVCAM
recipe retains its IMX219 and IMX258 modules. The kernel fragment selects
separate names and compatibles for the in-tree drivers; see
[driver coexistence](libcamera-driver-coexistence.md).
Device-tree deployment is selected unconditionally by the MCM-iMX8Pv2 machine
payload, independently of distro features. That payload always includes the
shared base and all six sensor overlays.

The fragment contains twelve settings, including
`CONFIG_VIDEO_IMX219_LIBCAMERA=y` and `CONFIG_VIDEO_IMX258_LIBCAMERA=y`.
The full kernel and external-module build from the source snapshot later
committed as `7ae70b98b3f1` passed packaging and QA. Both options were also
verified in the running DUT kernel. See the
[coexistence validation](libcamera-driver-coexistence.md#build-and-metadata-verification)
for the tested kernel release and remaining hardware limitations.

## Sensor overlay

`mcm-imx8pv2-imx219-libcamera-csi1.dtso` builds the separately deployed
`mcm-imx8pv2-imx219-libcamera-csi1.dtbo`. Apply it to the shared
`mcm-imx8pv2-libcamera-base.dtb` along with the required board/display overlays.
The standard vendor capture base is not compatible with this overlay. Select
at most one sensor overlay per connector. The shared base excludes the vendor capture
include and detaches the unused ISI endpoint; those changes cannot be undone
reliably by an overlay applied to a compiled vendor tree.

Only the shared base DTB and standalone sensor DTBOs are built and installed.
There are no premerged sensor-specific libcamera DTB targets. Configure the boot
flow to load the shared base, apply the required SBC peripheral/display overlays,
and then apply one libcamera sensor overlay per active connector before booting
the kernel.
The shared base alone does not include those peripheral/display overlays.

## CSI2 overlay

`mcm-imx8pv2-imx219-libcamera-csi2.dtso` builds the standalone
`mcm-imx8pv2-imx219-libcamera-csi2.dtbo`. The machine payload includes both the
CSI1 `-csi1.dtbo` and CSI2 `-csi2.dtbo` independently of distro features.

| Connection | CSI1 overlay | CSI2 overlay |
| --- | --- | --- |
| Sensor bus | I2C5 | I2C6 |
| Module enable | sbc_gpio GPIO6 | sbc_gpio GPIO11 |
| VANA control | sbc_gpio GPIO7 | sbc_gpio GPIO12 |
| Receiver | mipi_csi_0 | mipi_csi_1 |
| ISP | ISP0 external port 1 | ISP1 external port 1 |

The sensor address, two data lanes and 456 MHz link frequency are unchanged.
Both connectors share the 24 MHz CLKO2 output; its pinmux is owned by the
common base. IMX477 also uses the legacy power-down property on GPIO7/12 and
sets `csi_id` to 0/1 for CSI1/CSI2. IMX219 uses the upstream `reset-gpios`
enable binding, with active-high semantics, on GPIO6/11.

Choose at most one sensor overlay per connector. Overlay application and
reciprocal graph links were checked for all four standalone configurations
and all four CSI1/CSI2 sensor pairings, including two identical sensors.
These checks verify device-tree composition. CSI2 capture was subsequently
exercised but still shows the timing issue described above. Concurrent IMX219
streaming/scaling remains unvalidated. Both ISPs share the clock root, and only
one DW100 converter is available. Select the intended
camera using the index or identifier reported by `cam --list`.

All four DTBOs compile and all eight standalone/paired overlay graph checks
pass. See the coexistence guide for subsequent CSI2 capture results; concurrent
IMX219 streaming remains unvalidated.

## Machine device-tree payload

`conf/machine/include/machine-payload/mcm-imx8pv2.inc` unconditionally lists
`mcm-imx8pv2-libcamera-base.dtb` and all six IMX219/IMX258/IMX477 CSI1/CSI2 DTBOs.
`mcm-imx8pv2.conf` selects that payload through `KERNEL_DEVICETREE`; grouped
machine payloads reuse the same list. The distro include does not append
device-tree filenames. The `libcamera-imx` distro feature still controls
kernel driver configuration, independently of which DTBs/DTBOs are built.

## Configuration scope

`conf/distro/include/compulab-libcamera-imx.inc` enables `libcamera-imx`,
selects libcamera 0.6.0 and chooses image runtime packages. Version preference
and image contents stay in distro/image scope rather than a recipe datastore.

`recipes-multimedia/libcamera/libcamera_0.6.0.bbappend` owns the pipeline
selection, GStreamer option and FCQueue patch. These settings apply only when
`DISTRO_FEATURES` contains `libcamera-imx`; otherwise the original recipe
settings are retained. The VVCAM modules remain packaged in either case;
the opt-in kernel fragment gives the in-tree IMX219/IMX258 modules separate
identities. Device-tree outputs remain controlled unconditionally by the
machine payload.

## Optional tuning parameters and startup diagnostics

The `libcamera-imx` recipe patches handle absent optional colour-gain curves
without logging a malformed-YAML error. Explicitly supplied malformed curves
still produce diagnostics. Explicit manual temperature requests without a curve
warn and preserve the previous gains/temperature. Missing calibration is reported
at INFO; automatic grey-world AWB remains available. Manual colour-temperature
accuracy requires a measured `colourGains` curve, which is not fabricated by
this BSP.

The IMX219 and IMX477 profiles explicitly select uniform 5x5 exposure metering
for i.MX8MP and grey-world AWB. These match the previous fallback algorithms.
The existing IMX219 lens-shading tables are preserved. IMX477 now has a baseline
`imx477.yaml`, rather than relying on `uncalibrated.yaml`; it is not a fully
calibrated camera/lens profile. The sensor-helper black-level default matches
the previous fallback, so this change does not alter the default subtraction.

Build and install the matching `libcamera` and `libcamera-gst` packages. No
kernel, device-tree or reboot change is needed for these tuning updates.
Verify `cam -l` and capture from each connected camera. The earlier startup
WARN/ERROR messages should be absent, with the calibration limitation retained
as an INFO message. Production image quality and manual colour-temperature
control still require calibration with the actual camera modules.

DUT validation with IMX477 on CSI1 and IMX219 on CSI2: `cam -l` and ten
1920x1080 NV12 frames from each sensor, captured individually, completed
without WARN/ERROR messages. An intentionally malformed `colourGains` node
still produced parser diagnostics. An unsupported manual 6500 K request
warned and preserved the previous 5000 K metadata and gains. These short
checks verify initialization and capture, not full image calibration or
concurrent streaming.
