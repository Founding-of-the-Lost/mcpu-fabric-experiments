set root [file normalize [file join [file dirname [info script]] ..]]
create_project audit_xsim [file join $root audit_xsim] -part xc7k325tffg676-2 -force
add_files [list [file join $root mcpu_bank.v] [file join $root mcpu_uart.v] [file join $root mcpu_stream_top.v]]
add_files -fileset sim_1 [file join $root tb_stream.sv]
set_property top tb_stream [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
launch_simulation
close_sim

