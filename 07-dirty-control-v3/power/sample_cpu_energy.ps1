param([Parameter(Mandatory=$true)][string]$Executable,[Parameter(Mandatory=$true)][string]$Output)
$ErrorActionPreference='Stop'
$energyCounter=New-Object System.Diagnostics.PerformanceCounter('Energy Meter','Energy','RAPL_Package0_PKG',$true)
$timeCounter=New-Object System.Diagnostics.PerformanceCounter('Energy Meter','Time','RAPL_Package0_PKG',$true)
$powerCounter=New-Object System.Diagnostics.PerformanceCounter('Energy Meter','Power','RAPL_Package0_PKG',$true)
$metadata=[ordered]@{type='metadata';energy_help=$energyCounter.CounterHelp;power_help=$powerCounter.CounterHelp;time_help=$timeCounter.CounterHelp;energy_units='picowatt-hours';joules_per_energy_unit=3.6e-9;meter='RAPL_Package0_PKG';scope='whole CPU package, includes background work; not wall power or thread-only attribution'}
if($metadata.energy_help -notmatch 'picowatt-hours'){throw 'Unexpected counter energy units'}
$writer=[IO.StreamWriter]::new($Output,$false,[Text.UTF8Encoding]::new($false))
try {
 $writer.WriteLine(($metadata|ConvertTo-Json -Compress));$writer.Flush()
 foreach($trial in 1..2){
  foreach($scenario in @('idle','dense','idle','zero','idle','updates','idle')){
   $energyBefore=[uint64]$energyCounter.RawValue;$meterBefore=[uint64]$timeCounter.RawValue;$clock=[Diagnostics.Stopwatch]::StartNew()
   $job=$null
   if($scenario -eq 'idle'){Start-Sleep -Seconds 5}
   else {$result=& $Executable --energy-load 10 $scenario;if($LASTEXITCODE -ne 0){throw "Energy workload failed: $scenario"};$job=$result|ConvertFrom-Json}
   $energyAfter=[uint64]$energyCounter.RawValue;$meterAfter=[uint64]$timeCounter.RawValue;$clock.Stop()
   if($energyAfter -le $energyBefore){throw 'Non-increasing package energy'}
   $joules=([double]($energyAfter-$energyBefore))*3.6e-9
   $record=[ordered]@{type='sample';trial=$trial;scenario=$scenario;energy_before_pwh=$energyBefore;energy_after_pwh=$energyAfter;meter_time_before_ms=$meterBefore;meter_time_after_ms=$meterAfter;wall_seconds=$clock.Elapsed.TotalSeconds;joules=$joules;average_package_watts=$joules/$clock.Elapsed.TotalSeconds;jobs=$job.jobs;workload=$job;utc=[DateTime]::UtcNow.ToString('o')}
   $line=$record|ConvertTo-Json -Depth 6 -Compress;$writer.WriteLine($line);$writer.Flush();Write-Output $line
  }
 }
}finally {$writer.Dispose();$energyCounter.Dispose();$timeCounter.Dispose();$powerCounter.Dispose()}