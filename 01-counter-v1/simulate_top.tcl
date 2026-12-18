set root [file dirname [info script]]
create_project simtop [file join $root simtop] -part xc7k325tffg676-2 -force
add_files [list [file join $root mcpu_bank.v] [file join $root mcpu_top.v]]
add_files -fileset sim_1 [file join $root tb_top.v]
set_property top tb_top [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
launch_simulation
close_sim
