################################################################################
# syn_nmc_dram.tcl
# Cadence Genus Synthesis Script — NMC DRAM Controller
# Technology : TSMC 65nm GP+ (tcbn65gplusbwp12t)
# Target     : 500 MHz
# Run with   : genus -legacy_ui -f syn_nmc_dram.tcl
################################################################################

# ----------------------------------------------------------------------------
# 1. Library setup
#    Using TSMC 65nm GP+ standard cell library (tcbn65gplusbwp12t)
#    wc  = worst case  (setup timing — most conservative)
#    bc  = best case   (hold timing check)
#    ttc = typical     (power estimation)
# ----------------------------------------------------------------------------
set SYN_DIR "/home/coep/Documents/RISC-V DATA/M_TECH_PROJ"

set_attribute lib_search_path $SYN_DIR /

set_attribute library [list \
    $SYN_DIR/tcbn65gplusbwp12twc.lib \
    $SYN_DIR/tcbn65gplusbwp12tbc.lib \
    $SYN_DIR/tcbn65gplusbwp12ttc.lib] /

# ----------------------------------------------------------------------------
# 2. RTL source files
#    Option A (recommended): use filelist
#    Option B: set RTL_DIR and read individually
# ----------------------------------------------------------------------------

# Option A — filelist (copy nmc_dram.v and ai_compute_32bit.v to working dir)
read_hdl -language v2001 -f filelist_nmc_dram.f

# Option B — direct paths (uncomment and update if files are elsewhere)
# set RTL_DIR "../../rtl/accel"
# read_hdl -language v2001 "$RTL_DIR/nmc_dram.v"
# read_hdl -language v2001 "$RTL_DIR/ai_compute_32bit.v"

# ----------------------------------------------------------------------------
# 3. Elaborate design with parameters matching simulation
# ----------------------------------------------------------------------------
elaborate nmc_dram \
    -parameter "ADDR_WIDTH=8 DATA_WIDTH=32 MEM_DEPTH=256 PARALLEL_MACS=4"

check_design -unresolved

# ----------------------------------------------------------------------------
# 4. Apply timing constraints
# ----------------------------------------------------------------------------
read_sdc nmc_dram_constraints.sdc

# ----------------------------------------------------------------------------
# 5. SRAM handling
#    mem[] excluded using set_dont_touch.
#    Area 0.025 mm² and power 2.5 mW added manually from published data.
# ----------------------------------------------------------------------------
set_dont_touch [get_db insts -if {.ref_base_name =~ *mem*}]
set_dont_touch [get_db insts -if {.hier_name    =~ *mem_reg*}]

# ----------------------------------------------------------------------------
# 6. Synthesise
# ----------------------------------------------------------------------------
set_db syn_generic_effort  medium
set_db syn_map_effort      high
set_db syn_opt_effort      high

syn_generic
syn_map
syn_opt

# ----------------------------------------------------------------------------
# 7. Reports
# ----------------------------------------------------------------------------
set RPT_DIR "./reports_nmc"
file mkdir $RPT_DIR

report_timing -max_paths 20 -path_type full_clock \
    > $RPT_DIR/timing_setup.rpt

report_timing -max_paths 20 -path_type full_clock -late false \
    > $RPT_DIR/timing_hold.rpt

report_area -design nmc_dram \
    > $RPT_DIR/area.rpt

if {[file exists nmc_dram_activity.saif]} {
    read_saif nmc_dram_activity.saif
    puts "INFO: Using SAIF activity for power analysis"
} else {
    puts "INFO: No SAIF found — using default toggle rate (12.5%)"
}
report_power > $RPT_DIR/power.rpt

report_qor                        > $RPT_DIR/qor.rpt
report_constraint -all_violators  > $RPT_DIR/violations.rpt
report_cells                      > $RPT_DIR/cells.rpt

# ----------------------------------------------------------------------------
# 8. Write outputs
# ----------------------------------------------------------------------------
set OUT_DIR "./output_nmc"
file mkdir $OUT_DIR

write_hdl -generic                        > $OUT_DIR/nmc_dram_netlist.v
write_sdc                                 > $OUT_DIR/nmc_dram_out.sdc
write_sdf -version 2.1 -edges check_edge > $OUT_DIR/nmc_dram.sdf
write_db  $OUT_DIR/nmc_dram.db

puts "NMC DRAM synthesis complete. Reports in $RPT_DIR"
exit
################################################################################
