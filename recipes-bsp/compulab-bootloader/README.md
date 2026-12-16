# Optional generic-family bootloader update

> **Warning:** `compulab-bootloader` and `cl-firmware` are experimental and
> are not recommended for general or production use yet. They are optional and
> are not installed in images by default.

The packages implement an automatic bootloader update mechanism for the
generic `compulab-imx8mp` machine:

- `compulab-bootloader` builds and packages boot containers for the complete
  CompuLab i.MX8MP product family, including the supported `d1d8` and `d2d4`
  DRAM configurations. It is a firmware payload package, not the
  `virtual/bootloader` provider used to create the initial image.
- `cl-firmware` installs and enables a oneshot systemd service. The service
  reads the product name and DRAM option from the board EEPROM, maps them to
  the corresponding packaged boot container, and compares that container with
  the bootloader in `/dev/mmcblk2boot0`.
- When the images differ, the service writes the selected bootloader to eMMC
  boot0, verifies it by reading it back, and requests an immediate reboot after
  a successful update. On later boots, a matching image is left unchanged.

The device must therefore start with a working bootloader already installed in
eMMC boot0. This mechanism runs later from Linux and must not be treated as a
replacement for the normal manufacturing or recovery procedure.

## Optional enablement

To evaluate the mechanism with `MACHINE = "compulab-imx8mp"`, explicitly add
both packages to the image from `conf/local.conf`:

```bitbake
CORE_IMAGE_EXTRA_INSTALL:append = " compulab-bootloader cl-firmware"
```

The recipe always builds the complete family matrix. Each machine/DRAM pair
uses a separate U-Boot build directory, and the installed payload includes
`/boot/compulab-bootloader/SHA256SUMS` for integrity checks.

Enabling `cl-firmware` authorizes an automatic write to eMMC boot0 during
system startup. Keep a tested recovery path available while evaluating it.

## U-Boot versions

The bundle follows `PREFERRED_VERSION_u-boot-compulab` (2023.04 by default).
With 2026.04, it builds one all-capacity image per machine, including
MCM-iMX8Pv2, and omits DRAM suffixes from payload filenames. The updater
selects filenames for the same preferred version. See
[version selection](../../Documentation/u-boot-versions.md).
