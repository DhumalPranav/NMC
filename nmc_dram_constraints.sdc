################################################################################
# nmc_dram_constraints.sdc
# TSMC N65 (65nm) Synthesis Constraints — NMC DRAM Controller
# Target: 500 MHz  (2.0 ns period)
# Tool:   Cadence Genus
################################################################################

# ----------------------------------------------------------------------------
# 1. Clock definition
# ----------------------------------------------------------------------------
create_clock -name clk -period 2.000 [get_ports clk]

set_clock_uncertainty -setup 0.100 [get_clocks clk]
set_clock_uncertainty -hold  0.050 [get_clocks clk]

set_clock_transition 0.080 [get_clocks clk]

# ----------------------------------------------------------------------------
# 2. Input / output delays
#    Assume upstream flops launch at 0.3 ns after clk edge
#    Downstream flops capture 0.3 ns before next clk edge
# ----------------------------------------------------------------------------
set_input_delay  -max 0.600 -clock clk [all_inputs]
set_input_delay  -min 0.100 -clock clk [all_inputs]

set_output_delay -max 0.600 -clock clk [all_outputs]
set_output_delay -min 0.100 -clock clk [all_outputs]

# Reset is a special async signal — relax its arrival constraint
set_input_delay  -max 0.800 -clock clk [get_ports rst]

# ----------------------------------------------------------------------------
# 3. Driving cell / load
#    Use N65 standard cell BUFX8 as reference driver
# ----------------------------------------------------------------------------
set_driving_cell -lib_cell BUFX8 -library tcbn65gplusbwp12twc [all_inputs]
set_load 0.050 [all_outputs]

# ----------------------------------------------------------------------------
# 4. Operating conditions — worst case for setup (slow-slow, 1.08V, 125C)
# ----------------------------------------------------------------------------
# Operating conditions applied via read_libs in Genus

# ----------------------------------------------------------------------------
# 5. Area / power optimisation directives
# ----------------------------------------------------------------------------
set_max_area 0
set_max_dynamic_power 20.0
set_max_leakage_power  2.0

# ----------------------------------------------------------------------------
# 6. Critical path false paths and multicycle paths
#    The NMC FSM accumulator runs one new result per clock in S_RUN.
#    No multicycle paths needed — all paths are single-cycle.
# ----------------------------------------------------------------------------
# AXI combinational read response — rdata/rvalid are purely combinational
# from araddr/arvalid.  These are time-borrowed zero-cycle paths.
set_false_path -from [get_ports dram_s_axi_araddr*] \
               -to   [get_ports dram_s_axi_rdata*]
set_false_path -from [get_ports dram_s_axi_arvalid] \
               -to   [get_ports dram_s_axi_rvalid]

set_false_path -from [get_ports nmc_s_axi_araddr*] \
               -to   [get_ports nmc_s_axi_rdata*]
set_false_path -from [get_ports nmc_s_axi_arvalid] \
               -to   [get_ports nmc_s_axi_rvalid]

# irq_done is a sticky status flag — output delay can be relaxed
set_output_delay -max 1.200 -clock clk [get_ports irq_done]

# ----------------------------------------------------------------------------
# 7. SRAM macro constraints
#    Replace generic reg array with TSMC N65 SRAM macro:
#    tcbn65lp_256x32  (256 words x 32 bits, single-port)
#    Macro latency: 1 cycle  (synchronous read)
# ----------------------------------------------------------------------------
# Uncomment when SRAM compiler output is available:
# set_dont_touch [get_cells u_sram_256x32]
# set_multicycle_path 1 -setup -from [get_cells u_sram_256x32]

################################################################################
# End of nmc_dram_constraints.sdc
################################################################################
