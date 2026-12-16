# U-Boot version selection

The `wrynose-6.18.20-2.0.0` branch supports both bootloader versions. Set
one exact preferred version in `conf/local.conf`; no layer branch change is
needed:

```bitbake
PREFERRED_VERSION_u-boot-compulab = "2026.04"
```

The default remains `2023.04`. To switch back:

```bitbake
PREFERRED_VERSION_u-boot-compulab = "2023.04"
```

| Setting | 2023.04 | 2026.04 |
|---|---|---|
| Source branch | `u-boot-compulab_v2023.04-d1d8_d2d4` (MCM-iMX8Pv2 uses its `-devel` branch) | `u-boot-compulab_v2026.04-imx8mp` |
| Configuration | Machine defconfig and DRAM fragments | `compulab-imx8mp_defconfig`, `<machine>.config` and all DRAM/MRR fragments |
| DRAM selection | `DRAM_CONF = "d1d8"` or `"d2d4"`; MCM-iMX8Pv2 already supports all capacities | All supported capacities detected automatically; `DRAM_CONF` is ignored |
| Installed image link | `/boot/flash.bin-<machine>-<dram>` | `/boot/flash.bin-<machine>` |
| Optional family payload | `imx-boot_<machine>_<dram>` | `imx-boot_<machine>` |

Both versions deploy `flash.bin`, `flash.bin.tagged` and `imx-boot`, and
install `/etc/u-boot-initial-env` in the bootloader environment package.
The generic `compulab-imx8mp` machine uses the `ucm-imx8m-plus` hardware
target for either version.

Every 2026.04 target uses the same fragment sequence after its common defconfig:

```text
${UBOOT_CONFIG_BASENAME}.config d0.config d1.config d2.config d4.config d8.config lpddr_mrr_probe.config
```

The optional family bundle uses this sequence for each hardware target too.


Build the selected bootloader normally:

```sh
bitbake u-boot-compulab
```

Confirm selection and generated configuration before building:

```sh
bitbake-getvar -r u-boot-compulab PV
bitbake-getvar -r u-boot-compulab SRCBRANCH
bitbake-getvar -r u-boot-compulab UBOOT_MACHINE
bitbake-getvar -r u-boot-compulab COMPULAB_UBOOT_CONFIG_FRAGMENTS
```

An enabled devtool workspace can override the source checkout independently
of recipe selection; use a checkout matching the selected version.

## Optional bootloader bundles

`compulab-bootloader` follows the same preferred version and selects the
corresponding defconfig, DRAM handling and output filenames. Its internal
`all` build variant for 2026.04 is not a DRAM fragment or a `DRAM_CONF` value.
`cl-firmware` uses matching filenames for the selected version.
The existing package enablement policy is unchanged.

For independently built family images, keep the existing include:

```bitbake
require conf/u-boot-family-multiconfig.conf
```

Then build the aggregate explicitly:

```sh
bitbake u-boot-compulab-multi
```

The include selects fourteen machine/DRAM multiconfigs for 2023.04 or eight
all-capacity machine multiconfigs for 2026.04, including MCM-iMX8Pv2.
Copy the corresponding templates from `templates/multiconfig/` into the
build's `conf/multiconfig/` directory. Keep the preferred-version setting
unconditional so all multiconfigs inherit it.

The legacy `conf/dram-multiconfig.conf` only enables its `d1d8`/`d2d4`
subbuilds for 2023.04. It does not create redundant DRAM builds for 2026.04.
