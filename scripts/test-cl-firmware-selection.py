#!/usr/bin/env python3
"""Check firmware filename selection without running firmware updates."""

import os
from pathlib import Path
import subprocess
import tempfile


def main():
    script = Path(__file__).resolve().parents[1] / "recipes-desktop/cl-firmware/files/cl-firmware.sh"
    prefix = script.read_text().split("nothing_to_do()", 1)[0]
    products = {
        "IOTDIN-IMX8P": "iotdin-imx8p",
        "IOTG-IMX8PLUS": "iot-gate-imx8plus",
        "IOTG-IMX8PV2": "iot-gate-imx8pv2",
        "MCM-IMX8PLUS": "mcm-imx8m-plus",
        "UCM-IMX8PLUS": "ucm-imx8m-plus",
        "SOM-IMX8PLUS": "som-imx8m-plus",
        "UNKNOWN": "empty_eeprom",
        "": "empty_eeprom",
    }
    for machine in ("iot-gate-imx8plus", "iot-gate-imx8pv2", "iotdin-imx8p",
                    "mcm-imx8m-plus", "mcm-imx8pv2", "som-imx8m-plus",
                    "ucm-imx8m-plus", "ucm-imx8m-plus-sbev"):
        products[machine] = machine
    dram_map = {"D1": "d1d8", "D2": "d2d4", "D4": "d2d4", "D8": "d1d8"}
    mock = r'''
eeprom-util() {
    printf 'read\n' >> "$TEST_COUNTER"
    printf 'Product Name: %s\nProduct Options: SKU-%s\n' "$TEST_PRODUCT" "$TEST_DRAM"
}
firmware_name
'''
    with tempfile.TemporaryDirectory(prefix="cl-firmware-selection-") as folder:
        work = Path(folder)
        for version in ("2023.04", "2026.04"):
            body = prefix.replace("@COMPULAB_UBOOT_VERSION@", version)
            body = body.replace("/dev/kmsg", str(work / "log"))
            for product, machine in products.items():
                for dram in ("D1", "D2", "D4", "D8", ""):
                    counter = work / "reads"
                    counter.unlink(missing_ok=True)
                    env = dict(os.environ, TEST_PRODUCT=product, TEST_DRAM=dram,
                               TEST_COUNTER=str(counter))
                    result = subprocess.run(["bash", "-s"], input=body + mock,
                                            text=True, capture_output=True,
                                            env=env, check=True, timeout=10)
                    expected = "imx-boot_" + machine
                    if version == "2023.04":
                        expected += "_" + dram_map.get(dram, "empty_eeprom")
                    assert result.stdout.strip() == expected, (version, product, dram, result.stdout)
                    assert counter.read_text().splitlines() == ["read"]
    print("PASS: 2023.04 DRAM-specific and 2026.04 all-capacity filename selection")


if __name__ == "__main__":
    main()
