# Optional vendor implementation of the open-synthesized netlist.
# Installed tool license checks remain in force; no license/DRC/timing overrides.
set root [file dirname [info script]]
set_param general.maxThreads 8
read_edif [file join $root grid_top.edf]
link_design -top grid_top -part xc7k325tffg676-2
read_xdc [file join $root openxc7.xdc]
if {[llength [get_ports clk50]] != 1 || [llength [get_ports uart_rx]] != 1 || [llength [get_ports uart_tx]] != 1} {error "Port identity mismatch"}
opt_design
place_design
phys_opt_design
route_design
report_utilization -file [file join $root vivado-utilization.rpt]
report_timing_summary -report_unconstrained -file [file join $root vivado-timing.rpt]
report_drc -file [file join $root vivado-drc.rpt]
set paths [get_timing_paths -delay_type max -max_paths 1]
if {[llength $paths] != 1} {error "Missing setup path"}
set slack [get_property SLACK [lindex $paths 0]]
if {$slack < 0} {error "Setup timing failed: $slack"}
set holds [get_timing_paths -delay_type min -max_paths 1]
if {[llength $holds] != 1 || [get_property SLACK [lindex $holds 0]] < 0} {error "Hold timing failed"}
write_checkpoint -force [file join $root grid-routed.dcp]
write_bitstream -force [file join $root mcpu_grid_vivado.bit]
puts "VIVADO_IMPLEMENTATION_PASS setup_slack_ns=$slack"