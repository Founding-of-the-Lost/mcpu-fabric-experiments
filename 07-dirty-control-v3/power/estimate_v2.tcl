# Unplaced vectorless estimate only, not a wattmeter reading.
set root [file dirname [info script]]
read_edif [file join $root bank_top.edf]
link_design -top bank_top -part xc7k325tffg676-2
read_xdc [file join $root openxc7.xdc]
report_utilization -file [file join $root v2-utilization.rpt]
report_power -file [file join $root v2-vectorless-power.rpt]
puts "VECTORLESS_REPORT_COMPLETED_UNPLACED_NOT_MEASURED"