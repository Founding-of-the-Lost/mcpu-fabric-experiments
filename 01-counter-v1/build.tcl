set root [file dirname [info script]]
create_project mcpu [file join $root build] -part xc7k325tffg676-2 -force
add_files [list [file join $root mcpu_bank.v] [file join $root mcpu_top.v]]
add_files -fileset constrs_1 [file join $root board.xdc]
create_ip -name vio -vendor xilinx.com -library ip -module_name mcpu_vio
set_property -dict [list CONFIG.C_NUM_PROBE_IN {5} CONFIG.C_NUM_PROBE_OUT {5} CONFIG.C_PROBE_IN0_WIDTH {64} CONFIG.C_PROBE_IN1_WIDTH {64} CONFIG.C_PROBE_IN2_WIDTH {64} CONFIG.C_PROBE_IN3_WIDTH {32} CONFIG.C_PROBE_IN4_WIDTH {8} CONFIG.C_PROBE_OUT0_WIDTH {1} CONFIG.C_PROBE_OUT1_WIDTH {1} CONFIG.C_PROBE_OUT2_WIDTH {1} CONFIG.C_PROBE_OUT2_INIT_VAL {0x1} CONFIG.C_PROBE_OUT3_WIDTH {5} CONFIG.C_PROBE_OUT4_WIDTH {32} CONFIG.C_PROBE_OUT4_INIT_VAL {0xFFFFFFFF}] [get_ips mcpu_vio]
generate_target all [get_ips mcpu_vio]
set_property top mcpu_top [current_fileset]
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {error "Synthesis failed"}
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Implementation failed"}
open_run impl_1
report_timing_summary -file [file join $root timing.rpt]
report_utilization -file [file join $root utilization.rpt]
report_drc -file [file join $root drc.rpt]
write_debug_probes -force [file join $root mcpu.ltx]
if {[get_property SLACK [get_timing_paths -delay_type max -max_paths 1]] < 0} {error "Timing failed"}
file copy -force [file join $root build mcpu.runs impl_1 mcpu_top.bit] [file join $root mcpu.bit]

