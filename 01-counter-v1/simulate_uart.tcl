set root [file dirname [info script]]
create_project simuart [file join $root simuart] -part xc7k325tffg676-2 -force
add_files [list [file join $root mcpu_bank.v] [file join $root mcpu_uart.v] [file join $root mcpu_uart_top.v]]
add_files -fileset sim_1 [file join $root tb_uart.v]
set_property top tb_uart [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
launch_simulation
close_sim
