################################################################################
# syn_dram_controller.tcl
# Cadence Genus Synthesis Script — Normal DRAM Controller
# Technology : TSMC 65nm GP+ (tcbn65gplusbwp12t)
# Target     : 500 MHz
# Run with   : genus -legacy_ui -f syn_dram_controller.tcl
################################################################################

# ----------------------------------------------------------------------------
# 1. Library setup
# ----------------------------------------------------------------------------
set LIB_PATH "/path/to/tcbn65gplusbwp12t"   ;# update this path

set_db init_lib_search_path $LIB_PATH

read_libs \
    "$LIB_PATH/tcbn65gplusbwp12twc.lib \
     $LIB_PATH/tcbn65gplusbwp12tbc.lib \
     $LIB_PATH/tcbn65gplusbwp12ttc.lib"

# ----------------------------------------------------------------------------
# 2. RTL source files
# ----------------------------------------------------------------------------

# Option A — filelist
read_hdl -language v2001 -f filelist_dram_controller.f

# Option B — direct (uncomment if needed)
# read_hdl -language v2001 dram_controller.v

# ----------------------------------------------------------------------------
# 3. Elaborate
# ----------------------------------------------------------------------------
elaborate dram_controller \
    -parameter "ADDR_WIDTH=8 DATA_WIDTH=32 MEM_DEPTH=256"

check_design -unresolved

# ----------------------------------------------------------------------------
# 4. Constraints
# ----------------------------------------------------------------------------
read_sdc dram_controller_constraints.sdc

# ----------------------------------------------------------------------------
# 5. SRAM handling — same as NMC for fair comparison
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
set RPT_DIR "./reports_dram"
file mkdir $RPT_DIR

report_timing -max_paths 20 -path_type full_clock \
    > $RPT_DIR/timing_setup.rpt

report_timing -max_paths 20 -path_type full_clock -late false \
    > $RPT_DIR/timing_hold.rpt

report_area -design dram_controller \
    > $RPT_DIR/area.rpt

if {[file exists dram_ctrl_activity.saif]} {
    read_saif dram_ctrl_activity.saif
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
set OUT_DIR "./output_dram"
file mkdir $OUT_DIR

write_hdl -generic                        > $OUT_DIR/dram_controller_netlist.v
write_sdc                                 > $OUT_DIR/dram_controller_out.sdc
write_sdf -version 2.1 -edges check_edge > $OUT_DIR/dram_controller.sdf
write_db  $OUT_DIR/dram_controller.db

puts "Normal DRAM synthesis complete. Reports in $RPT_DIR"
exit
################################################################################
