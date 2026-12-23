# IMX219/IMX258 sensor-driver coexistence

Use kernel commit `7ae70b98b3f1` or a later revision containing these changes.
The `libcamera-imx` profile enables two additional kernel options:

```text
CONFIG_VIDEO_IMX219=m
CONFIG_VIDEO_IMX219_LIBCAMERA=y
CONFIG_VIDEO_IMX258=m
CONFIG_VIDEO_IMX258_LIBCAMERA=y
```

These options change the in-tree driver identities without copying the driver
sources. Builds with these options disabled retain the standard in-tree names,
compatibles and (for IMX258) ACPI matching. The options are local BSP extensions.

| Sensor | VVCAM module / I2C driver | In-tree module | In-tree I2C driver | Libcamera compatible |
| --- | --- | --- | --- | --- |
| IMX219 | `imx219` | `imx219_libcamera` | `imx219-libcamera` | `sony,imx219-libcamera` |
| IMX258 | `imx258` | `imx258_libcamera` | `imx258-libcamera` | `sony,imx258-pdaf-libcamera` |

The supplied IMX258 overlays select the PDAF variant with
`sony,imx258-pdaf-libcamera`. The non-PDAF variant remains available through
`sony,imx258-libcamera`. The libcamera variants do not match ordinary Sony
compatibles or the IMX258 ACPI ID. Vendor overlays and drivers retain their
original identities. Each physical sensor binds to one driver. Neither load order nor blacklisting selects the sensor
driver: its DT compatible does. Do not add an ordinary Sony compatible as a
fallback to the libcamera overlay.

The media subdevice names explicitly retain `imx219 <bus>-0010` and
`imx258 <bus>-0010`. This preserves libcamera sensor-helper, property and tuning
lookup. No libcamera source change is needed for the driver-name separation.
The IMX258 DW9714 lens association is unchanged. IMX477 already has a distinct
module and needs no changes.

## Packaging and ISP stack selection

The kernel recipe supplies the renamed in-tree modules in `kernel-modules`.
`kernel-module-isp-vvcam` retains both vendor sensor modules and their normal
package dependencies. No feature-dependent sensor-module deletion is needed.
The new kernel source changes must be available to the recipe through its
configured `linux-compulab_v6.18.20` branch or an enabled devtool workspace.
The layer retains `SRCREV = "${AUTOREV}"`; it does not pin a private commit
or automatically enable the workspace.

Use the libcamera base DTB and libcamera overlays for rkisp1, or the matching
vendor device trees and VVCAM stack. The existing `/chosen/compulab,libcamera`
marker and ISP service condition still select the userspace ISP startup.
Sensor-driver coexistence does not enable concurrent ownership of one ISP
by both capture stacks.

## Upgrading an existing DUT

Install matching modules and the four updated IMX219/IMX258 libcamera DTBOs.
Reinstall or rebuild the VVCAM packages if an earlier image omitted its sensor
modules. Existing manual in-tree `imx219.ko`/`imx258.ko` copies from earlier
hotfixes must be retired so the ordinary names resolve to the vendor modules.
Restore any local vendor-module diversion after preserving its original file
and checking the recorded diversion with `dpkg-divert --list`.

Build and install the complete matching kernel image, modules and device
trees, including external VVCAM/GPU modules; do not force new modules to use
an older kernel's release string. On the DUT, copy `Image` and the device trees
to `/run/media/boot-mmcblk2p1`, the active FAT boot partition. Copying only to
rootfs `/boot` does not update that boot path.

Run `depmod` for the installed kernel, select matching overlays, then reboot
before testing a sensor that was bound to an older driver. Changing camera
modules requires powering off. Keep the previous matching boot files and
modules for rollback.

```sh
modinfo -n imx219_libcamera
modinfo -n imx258_libcamera
modinfo -n imx219
modinfo -n imx258
modprobe imx219_libcamera
modprobe imx258_libcamera
modprobe imx219
modprobe imx258
cam -l
```

The first two paths should be under `kernel/drivers/media/i2c/`, the latter
two under `updates/`. The sensor model names in `cam -l` and the media graph
should retain their original model identifiers. Test enumeration and capture
on each intended connector after deployment; module/overlay build checks do
not establish hardware capture success.

## Build and metadata verification

Both renamed in-tree modules and both unchanged VVCAM sensor modules compiled
against a common kernel build. The standard in-tree build mode also compiled
and retained its ordinary Sony aliases. A combined module tree with the actual
vendor and renamed modules resolved each ordinary compatible to VVCAM and each
suffixed compatible to the corresponding libcamera module through depmod/kmod.

All four updated overlays compiled; twelve standalone/dual merges verified
compatibles, reciprocal endpoints and the IMX258 lens associations. Layer
metadata checks with `libcamera-imx` enabled and disabled confirmed that both
vendor sources remain included, no install-time sensor deletion remains, and
the kernel fragment is selected only for the opt-in build.

The DUT was subsequently updated with a complete kernel and external-module
rebuild: `6.18.20-compulab-5.0-gcf7cb7cdc8fe-dirty`. That tested source snapshot
was then committed as `7ae70b98b3f1`; committing did not rebuild the running
DUT kernel or change its reported release. All four IMX219/IMX258
drivers loaded together, and CSI2 IMX219 bound to `imx219-libcamera` while its
media model remained `imx219`. Libcamera enumerated both connected sensors
without IPA WARN/ERROR messages. Thirty 1080p NV12 frames were received from
each sensor individually. IMX477 ran at about 15 fps; longer IMX219 capture
still showed severe frame drops and the rkisp1 kernel warning
`irq delay is too long, buffers might not be in sync`. This timing issue remains
unresolved.

The user subsequently confirmed IMX258 capture separately on CSI1 and CSI2.
A short dual-IMX258 headless compositor run also completed: two 1920x1080 NV12
inputs, 1920x540 output at 15 fps, and 30 output buffers. The updated IMX258
tuning and fallback diagnostic policy removed the startup WARN/ERROR messages,
while uncharacterized sensor delays remain explicit at INFO. Lens movement,
autofocus algorithms, frame synchronization and sustained dual capture remain
unvalidated.

## AR0830 extension

The separate `CONFIG_VIDEO_AR0830_LIBCAMERA` driver follows the same
identity separation: `ar0830_libcamera` / `ar0830-libcamera` binds only
`onnn,ar0830-libcamera`, while the existing VVCAM `ar0830` module keeps
`onsemi,ar0830`. Both can remain installed. This is a new linear RAW10 driver
with a matching libcamera helper, rather than a rename of an existing
standard driver. See [AR0830 setup and validation limits](libcamera-ar0830.md).

## OV5647 extension

`CONFIG_VIDEO_OV5647_LIBCAMERA=y` builds the in-tree sensor as
`ov5647_libcamera` / `ov5647-libcamera`, binding only
`ovti,ov5647-libcamera`. The VVCAM `ov5647` module keeps `ovti,ov5647`.
The media model remains `ov5647`. The BSP option also adapts the in-tree
driver to the board's 24 MHz clock and limits sensor modes to the current
ISP graph's input width. See [OV5647 setup and validation limits](libcamera-ov5647.md).
