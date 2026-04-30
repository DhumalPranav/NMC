################################################################################
# filelist_nmc_dram.f
# Verilog filelist for NMC DRAM controller synthesis
# Usage in Genus: read_hdl -language v2001 -f filelist_nmc_dram.f
#
# Copy all files listed here into your synthesis working directory
# OR update the paths to point to your project structure
################################################################################

# ── NMC DRAM controller (top-level for this synthesis) ──────────────────────
nmc_dram.v

# ── Compute engine (instantiated inside nmc_dram) ───────────────────────────
ai_compute_32bit.v

################################################################################
# NOTE: Do NOT include the full SoC or CPU files.
# This synthesis targets only the nmc_dram module and its submodule.
################################################################################
