# Cadence Genus(TM) Synthesis Solution, Version 23.14-s090_1, built Feb 27 2025 10:49:50

# Date: Thu Apr 30 10:52:36 2026
# Host: vlsilab6.coeptech.ac.in (x86_64 w/Linux 5.14.0-611.47.1.el9_7.x86_64) (8cores*16cpus*1physical cpu*11th Gen Intel(R) Core(TM) i9-11900 @ 2.50GHz 16384KB)
# OS:   Rocky Linux 9.7 (Blue Onyx)

source syn_nmc_dram.tcl
genus -legacy_ui -f syn_nmc_dram.tcl | tee log_nmc.log
