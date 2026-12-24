# FIT images for CompuLab i.MX8MP

FIT support is opt-in for every CompuLab i.MX8MP machine, including grouped
family images. It uses OpenEmbedded's `linux-yocto-fitimage` recipe and the
kernel's existing standalone FIT target.

## Yocto

Add this to `conf/local.conf`:

```bitbake
require conf/distro/include/compulab-fitimage.inc
```

The configured kernel source must include `fitimage-imx8mp.config`. Publish
or export the kernel changes before a normal build when devtool's workspace
layer is disabled.

Build the FIT explicitly, or build the normal image:

```sh
bitbake linux-yocto-fitimage
bitbake sl-image-network-full-cmdline
```

The option exports compressed kernel artifacts from `linux-compulab`, adds
`linux-yocto-fitimage` to core images, and copies `fitImage` into WIC boot
partitions. The deployed `fitImage` and `fit-image.its` are under
`tmp/deploy/images/${MACHINE}/`; the package installs `/boot/fitImage`.
The ordinary kernel image and separate device trees are also available.
The manufacturing-tool kernel does not export the normal kernel's FIT inputs.

The FIT contains the machine's `KERNEL_DEVICETREE` payload, including any
enabled family groups. Repeated paths in grouped payloads are deduplicated;
DTB/DTBO basenames must be unique. Each machine defaults to U-Boot's
`CONFIG_DEFAULT_FDT_FILE` (the Linux `fdtfile` environment default), rather
than relying on payload order:

| Machine | Default FIT DTB |
| --- | --- |
| `compulab-imx8mp` | `ucm-imx8m-plus.dtb` |
| `ucm-imx8m-plus` | `ucm-imx8m-plus.dtb` |
| `ucm-imx8m-plus-sbev` | `sbev-ucmimx8plus.dtb` |
| `mcm-imx8m-plus` | `mcm-imx8m-plus.dtb` |
| `mcm-imx8pv2` | `mcm-imx8pv2.dtb` |
| `som-imx8m-plus` | `som-imx8m-plus.dtb` |
| `iot-gate-imx8plus` | `iot-gate-imx8plus.dtb` |
| `iot-gate-imx8pv2` | `iot-gate-imx8pv2.dtb` |
| `iotdin-imx8p` | `iotdin-imx8p.dtb` |

The generic machine uses the UCM bootloader target. The SBEV value comes
from the `SBEV_UCMIMX8PLUS` branch of that target's Kconfig. These names are
recorded in the layer; BitBake does not read an external U-Boot checkout.
Override `FIT_CONF_DEFAULT_DTB` in `local.conf` when needed:

```bitbake
FIT_CONF_DEFAULT_DTB = "mcm-imx8pv2-libcamera-base.dtb"
```

That DTB must occur in the selected machine payload. Load and entry defaults:

| Component | Address |
| --- | --- |
| Kernel load and entry | `0x40480000` |
| Base DTB | `0x43000000` |
| Overlay | `0x43800000` |

The standard OE FIT variables, including `INITRAMFS_IMAGE`, remain available.
For a separate initramfs, use an initramfs recipe with its own explicit
`PACKAGE_INSTALL`, excluding the FIT package to avoid a dependency cycle.

## Standalone kernel and Debian packages

Configure the kernel, merge the i.MX8MP FIT fragment, then build:

```sh
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- compulab_v8_defconfig
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- fitimage-imx8mp.config
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j8 bindeb-pkg
```

Use the same `O=/path/to/build` on every command for a separate build tree.
Host `u-boot-tools`, `device-tree-compiler` and Python 3 are required in
addition to the normal kernel/Debian build dependencies.

`CONFIG_FIT_IMAGE=y` makes `bindeb-pkg` generate the FIT and include
`/boot/fitImage-<kernel-release>` in the normal `linux-image` package.
Disabling it omits FIT generation and packaging, including stale FIT files.
`make fitImage` also works independently of Debian packaging.

The standalone fragment includes the complete CompuLab i.MX8MP DTB/overlay
set, defaulting to `ucm-imx8m-plus.dtb`. This differs from Yocto's
machine-specific selection. Narrow the standalone set using
`CONFIG_FIT_DEVICETREE` in menuconfig, or a make override:

```sh
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j8 bindeb-pkg \
    FIT_DEVICETREE="compulab/mcm-imx8pv2-libcamera-base.dtb compulab/sbc-mcm8pv2-hdmi.dtbo compulab/sbc-mcm8pv2-enet.dtbo compulab/mcm-imx8pv2-ov5647-libcamera-csi1.dtbo"
```

The standalone target defaults to `Image.gz`; it accepts `FIT_KERNEL_IMAGE`
and `FIT_INITRAMFS` overrides as described in the kernel's
`Documentation/arch/arm64/compulab-fit-image.rst`.

## U-Boot selection

FIT generation does not select the bootloader's boot command. With FIT and
OF-overlay support enabled in U-Boot, load the deployed FIT at an address
separate from its kernel and device-tree destinations, for example:

```sh
setenv fitaddr 0x48000000
load mmc 2:1 ${fitaddr} fitImage
bootm ${fitaddr}#conf-mcm-imx8pv2-libcamera-base.dtb#conf-sbc-mcm8pv2-hdmi.dtbo#conf-sbc-mcm8pv2-enet.dtbo#conf-mcm-imx8pv2-ov5647-libcamera-csi1.dtbo
```

Use configurations actually included in the FIT, and adjust the device,
partition and FIT filename for the installation. Debian uses a versioned
FIT filename. A standalone full-family FIT defaults to
`conf-ucm-imx8m-plus.dtb`; use the appropriate explicit configuration for
other boards. Booting the FIT on hardware is a separate validation step.

## Validation

The standalone i.MX8MP build generated a gzip FIT with all 213 selected
DTBs/overlays. Embedded payloads, hashes, load addresses and the default
configuration were checked. The shared target also passed an i.MX93 build
with IOT-LINK and two overlays.

Real `bindeb-pkg` builds passed with FIT enabled and disabled. The enabled
linux-image package contains a versioned FIT matching its kernel, while
the disabled build omits an existing stale FIT and skips its generation.

Yocto metadata parsed for MCM-iMX8Pv2 and the grouped family machine. All
nine machine configurations were also checked: each FIT default matches
U-Boot and is present in that machine's kernel payload. The OE
FIT compile/deploy tasks were exercised with real kernel and DTB inputs in
an isolated validation recipe; the MCM FIT contains 59 DTBs/overlays.
Normal BitBake dependency rebuilding and a complete WIC/rootfs build have
not been rerun. FIT booting on the DUT has not been tested.
