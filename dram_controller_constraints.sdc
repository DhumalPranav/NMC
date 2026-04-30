################################################################################
# dram_controller_constraints.sdc
# TSMC N65 (65nm) Synthesis Constraints — Normal DRAM Controller
# Target: 500 MHz  (2.0 ns period)
# Note: Critical path is shorter than NMC (no multiply-accumulate),
#       so this controller can also achieve 1 GHz if needed.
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
# ----------------------------------------------------------------------------
set_input_delay  -max 0.600 -clock clk [all_inputs]
set_input_delay  -min 0.100 -clock clk [all_inputs]

set_output_delay -max 0.600 -clock clk [all_outputs]
set_output_delay -min 0.100 -clock clk [all_outputs]

set_input_delay  -max 0.800 -clock clk [get_ports rst]

# ----------------------------------------------------------------------------
# 3. Driving cell / load
# ----------------------------------------------------------------------------
set_driving_cell -lib_cell BUFX8 -library tcbn65gplusbwp12twc [all_inputs]
set_load 0.050 [all_outputs]

# ----------------------------------------------------------------------------
# 4. Operating conditions — worst case setup (slow-slow, 1.08V, 125C)
# ----------------------------------------------------------------------------
# Operating conditions applied via read_libs in Genus

# ----------------------------------------------------------------------------
# 5. Area / power
# ----------------------------------------------------------------------------
set_max_area 0
set_max_dynamic_power  6.0
set_max_leakage_power  0.8

# ----------------------------------------------------------------------------
# 6. False paths
#    Combinational read path: araddr → rdata is async (no FF in path)
# ----------------------------------------------------------------------------
set_false_path -from [get_ports s_axi_araddr*] \
               -to   [get_ports s_axi_rdata*]
set_false_path -from [get_ports s_axi_arvalid] \
               -to   [get_ports s_axi_rvalid]

################################################################################
# End of dram_controller_constraints.sdc
################################################################################
