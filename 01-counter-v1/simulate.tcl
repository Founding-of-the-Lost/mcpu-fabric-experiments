set root [file dirname [info script]]
create_project simcheck [file join $root simbuild] -part xc7k325tffg676-2 -force
add_files [file join $root mcpu_bank.v]
add_files -fileset sim_1 [file join $root tb.v]
set_property top tb [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
launch_simulation
close_sim
