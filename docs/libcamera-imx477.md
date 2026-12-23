# IMX477 / libcamera trial on MCM-iMX8Pv2

This opt-in configuration targets SBC-MCM8PV2 with EB-EVCAMRPI and an IMX477
on CSI1. It uses the upstream media graph in the NXP 6.18.20 kernel:

    IMX477 -> imx-mipi-csis -> rkisp1 -> DW100 -> libcamera

The original VVCAM device trees remain available. CSI1 sensor detection,
capture and Wayland preview have been verified on hardware. CSI2 capture and
concurrent streaming remain untested; production image quality needs tuning.

## Enable and build

Add this line to `conf/local.conf` for the MCM-iMX8Pv2 build:

```bitbake
require conf/distro/include/compulab-libcamera-imx.inc
```

Then build the kernel, libcamera and runtime configuration:

```sh
bitbake virtual/kernel libcamera libcamera-imx-config kernel-module-isp-vvcam
```

The include pins libcamera 0.6.0, enables its `rkisp1`, `imx8-isi` and `uvcvideo`
pipelines and GStreamer plugin, and adds `libcamera-imx` to `DISTRO_FEATURES`.
The kernel recipe selects the in-tree `libcamera-imx.config` fragment through
`KERNEL_FEATURES`. It also adds the libcamera userspace packages to the image.
The machine configuration supplies the DTB/DTBO list independently. A full image build is optional for a manual trial: install the matching
kernel/modules, device tree and generated userspace packages together. The
VVCAM target builds matching vendor modules for a legacy-tree fallback.
Kernel/device-tree outputs are in `tmp/deploy/images/mcm-imx8pv2/`; Debian
packages are in `tmp/deploy/deb/` under the machine, `armv8a` and `all`
architecture directories. Include matching GPU modules when using the new kernel.

Use this shared base and the IMX477 sensor overlay in the U-Boot boot flow:

```text
compulab/mcm-imx8pv2-libcamera-base.dtb
compulab/mcm-imx8pv2-imx477-libcamera-csi1.dtbo
```

Check `fw_printenv loadfdt mmcdev mmcpart fdtfile` before installing the DTB.
On the tested device U-Boot uses `mmc 2:1`, the FAT partition mounted at
`/run/media/boot-mmcblk2p1`, and loads the DTB from that partition's root.
Updating only the root filesystem's `/boot` copy does not update the booted tree.
Use the deployed filename/path appropriate to that filesystem; some image
layouts flatten the `compulab/` directory. Keep a working boot entry available.
The shared base retains the upstream media graph. Apply the required board
and display overlays, followed by `mcm-imx8pv2-imx477-libcamera-csi1.dtbo`.
Do not apply a VVCAM sensor overlay to the libcamera graph.

## Wiring and clock assumptions

CSI1 is I2C5 at address 0x1a, with two MIPI data lanes, a 456 MHz link frequency,
and a 24 MHz reference supplied by CCM_CLKO2 on GPIO1_IO15. The board owns the
clock pinmux. The ISP core is assigned 400 MHz; CSI1 retains its upstream
250 MHz wrapper clock. EB-EVCAMIQL's Si5351 remains disabled. The camera enable/reset is sbc_gpio GPIO6 (CSI1_PWR_DWN);
the adapter's 3.3 V supply is hard-wired, so no GPIO8 power switch is described.
GPIO7 is CSI1_RST, which is not routed by EB-EVCAMRPI. The external CSI
receiver feeds ISP port 1 using a 12-bit parallel pixel link; ISP port 0
requires an internal receiver that i.MX8MP does not provide. See the [EB-EVCAMRPI schematic](https://www.compulab.com/wp-content/uploads/2025/11/EB-EVCAMRPI-datasheet.pdf).

The camera module generates its 2.8 V analog, 1.05 V core and 1.8 V I/O supplies
from the fixed 3.3 V rail. The fixed regulators describe those rails; they do
not program external voltages. The in-tree BSP sensor driver expects the legacy
`rst-gpios`, `csi_id` and uppercase supply names used by this tree.

## Runtime selection

`libcamera-imx-config` prevents automatic alias loading of the four VVCAM
modules. This is needed because VVCAM and rkisp1 advertise the same ISP
compatible. The existing vendor `run.sh` can still load its modules explicitly
when booting a legacy camera tree. A systemd drop-in skips `imx8-isp.service`
only when `/chosen/compulab,libcamera` is present, as in the new tree.

After rebooting with the new kernel and tree, inspect the graph first:

```sh
media-ctl -p
cam --list
```

The graph should contain the IMX477, mainline CSI receiver, and rkisp1 ISP,
statistics and parameters entities. VVCAM nodes indicate the wrong camera stack.
Capture files and try a preview:

```sh
cam -c 1 --capture=30 --file
export XDG_RUNTIME_DIR=/run/user/0
export WAYLAND_DISPLAY=wayland-0
gst-launch-1.0 -e libcamerasrc \
    ! video/x-raw,width=1920,height=1080,format=NV12 \
    ! queue max-size-buffers=3 max-size-bytes=0 max-size-time=0 leaky=downstream \
    ! waylandsink sync=false
```

Select the camera index reported by `cam --list`. The display environment above
assumes a root-owned Wayland session; adjust it for the active compositor user.
The existing `cl-camera` V4L2/VVCAM workflow does not configure libcamera's media
graph and is not the test application for this setup.

Select NV12 explicitly: unconstrained format negotiation can select GRAY8 and
introduce a slow software conversion before the display sink. The queue decouples
capture from display and discards old frames if the display falls behind.
`sync=false` displays frames as they arrive. For a 4K preview, use
`width=3840,height=2160` with the same pipeline.

The opt-in include also adds a libcamera 0.6.0 backport of the submitted upstream
[FCQueue fix](https://patchwork.libcamera.org/patch/28085/). The rkisp1 pipeline's
frame numbers can skip after dropped frames; modulo indexing can then overwrite
a context that is still in use and abort with `Frame context ... overwritten`.
The patch stores contexts in allocation order and looks them up by frame number.

## Tuning and scope

The opt-in libcamera recipe installs an IMX477 baseline rkisp1 profile and
adds the sensor-helper black level of 4096 (16-bit scale), matching the existing
fallback and Raspberry Pi IMX477 tuning. The baseline explicitly selects uniform
5x5 exposure metering and automatic grey-world white balance. Dedicated
black-level validation, colour and lens-shading calibration are still needed
to assess production image quality.
Raspberry Pi IPA tuning JSON and NXP `isp-imx` calibration XML are not rkisp1
profiles. CSI2 overlays are available; CSI2 capture, concurrent streaming and autofocus
have not been validated on hardware.

To return to VVCAM, select the original kernel/device-tree boot entry, or
rebuild/install the VVCAM modules for the trial kernel before using a legacy
camera tree with it. External modules must match the kernel release. The ISP
service runs for a legacy tree because it has no libcamera marker. Remove the
optional config package and include when ending the trial; normal builds then use the original recipe
configuration and automatic module loading.

## Build validation

The opt-in BitBake build of the kernel, libcamera, runtime configuration and
VVCAM modules completed successfully. Package QA passed. The deployed DTB was
checked for the upstream media graph, reciprocal CSI1/ISP endpoints, two data
lanes, 456 MHz link frequency, 24 MHz reference clock and 400 MHz ISP clock.
The IMX477, rkisp1 and DW100 module versions match the built kernel release.
The legacy AR0830 tree was compiled separately and retained its vendor graph.
The initial hardware boot exposed incorrect ISP-port and enable-GPIO settings;
these are corrected to port 1 / parallel bus and GPIO6. The sensor driver also
caches controls before runtime PM is enabled, preventing usage-count underflows
at probe. After installing the DTB on the actual FAT boot partition and
rebooting, IMX477 probes and libcamera enumerates the complete pipeline.
A 30-frame 1280x720 NV12 capture completed at approximately 15 fps without
runtime-PM underflow or ISP probe errors. Image quality still requires
dedicated sensor/lens tuning.

The follow-up runtime-PM driver fix was rebuilt as a standalone module against
the running kernel artifacts and tested after reboot. The full image was not
rebuilt for this follow-up. The active boot-partition DTB and root-filesystem
copy both contain the port-1/GPIO6 fixes.

The GStreamer follow-up reproduced an FCQueue abort at both 1080p and 4K.
After installing the backported libcamera package and rebooting, the NV12
Wayland preview displayed 519 frames in 34.75 seconds (14.94 fps) at 1920x1080
and 837 frames in 54.93 seconds (15.24 fps) at 3840x2160, without an abort.
Repeated pre-fix crashes also left capture running at about 1 fps, including
with the original package restored; a reboot cleared that state. Merely
requesting a framerate did not clear it. Calibration warnings still occur with
the generic tuning profile. These tests used the existing kernel and DTB.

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

`mcm-imx8pv2-imx477-libcamera-csi1.dtso` builds the separately deployed
`mcm-imx8pv2-imx477-libcamera-csi1.dtbo`. Apply it to the shared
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

`mcm-imx8pv2-imx477-libcamera-csi2.dtso` builds the standalone
`mcm-imx8pv2-imx477-libcamera-csi2.dtbo`. The machine payload includes both the
CSI1 `-csi1.dtbo` and CSI2 `-csi2.dtbo` independently of distro features.

| Connection | CSI1 overlay | CSI2 overlay |
| --- | --- | --- |
| Sensor bus | I2C5 | I2C6 |
| Module enable | sbc_gpio GPIO6 | sbc_gpio GPIO11 |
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
This verifies device-tree composition; CSI2 IMX477 capture and simultaneous
IMX219/IMX477 streaming/scaling remain untested. Both ISPs share the
clock root, and only one DW100 converter is available. Select the intended
camera using the index or identifier reported by `cam --list`.

All four DTBOs compile and all eight standalone/paired overlay graph checks
pass. CSI2 IMX477 capture and simultaneous IMX219/IMX477 streaming remain
unvalidated.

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
