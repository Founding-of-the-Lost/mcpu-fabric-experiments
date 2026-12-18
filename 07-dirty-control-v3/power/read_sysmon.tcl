# Read-only JTAG system-monitor inspection. No programming or configuration writes.
set root [file dirname [info script]]
open_hw_manager
connect_hw_server
set targets [get_hw_targets -quiet *Digilent/XXXXXXXXXXXX]
if {[llength $targets]!=1} {error "Expected reviewed target"}
current_hw_target [lindex $targets 0]
open_hw_target
set device [get_hw_devices xc7k325t_0]
refresh_hw_device -update_hw_probes false $device
set monitors [get_hw_sysmons -of_objects $device]
if {[llength $monitors]!=1} {error "Expected one XADC"}
set monitor [lindex $monitors 0]
refresh_hw_sysmon $monitor
report_property -all $monitor -file [file join $root xadc-properties.txt]
set f [open [file join $root xadc-samples.tsv] w]
foreach sample {0 1 2 3 4} {
 refresh_hw_sysmon $monitor
 foreach prop [list_property $monitor] {
  if {[regexp -nocase {temperature|vcc|current|power} $prop]} {puts $f "$sample\t$prop\t[get_property $prop $monitor]"}
 }
}
close $f
close_hw_target
disconnect_hw_server
close_hw_manager