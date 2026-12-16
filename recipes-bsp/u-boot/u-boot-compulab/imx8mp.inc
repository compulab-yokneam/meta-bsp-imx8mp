# 2023.04 uses its legacy DRAM selection. All 2026.04 machines use the
# target fragment followed by every capacity and the MRR probe fragment.
COMPULAB_UBOOT_CONFIG_FRAGMENTS = "${@'${UBOOT_CONFIG_BASENAME}.config d0.config d1.config d2.config d4.config d8.config lpddr_mrr_probe.config' if d.getVar('PV') == '2026.04' else 'd0.config ${DRAM_CONF}.config'}"

UBOOT_CONFIG_FRAGMENTS[sd] = "${COMPULAB_UBOOT_CONFIG_FRAGMENTS}"
UBOOT_CONFIG_FRAGMENTS[mfgtool] = "${COMPULAB_UBOOT_CONFIG_FRAGMENTS}"
