# Explicit programming entry point. Not invoked by build or tests.
set root [file dirname [info script]]
set bitfile [file join $root artifacts mcpu_stream.bit]
if {![file exists $bitfile]} {error "Missing reviewed UART bitstream"}
open_hw_manager
connect_hw_server
set targets [get_hw_targets -quiet *Digilent/XXXXXXXXXXXX]
if {[llength $targets] != 1} {error "Expected exactly the reviewed Digilent target"}
current_hw_target [lindex $targets 0]
open_hw_target
set devices [get_hw_devices -quiet xc7k325t_0]
if {[llength $devices] != 1} {error "Expected one XC7K325T device"}
set device [lindex $devices 0]
current_hw_device $device
set_property PROGRAM.FILE $bitfile $device
set_property PROBES.FILE {} $device
program_hw_devices $device
close_hw_target
disconnect_hw_server
close_hw_manager

