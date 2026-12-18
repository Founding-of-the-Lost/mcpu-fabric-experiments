$ErrorActionPreference='Stop'
$stage='C:\Users\user\AppData\Local\Temp\mcpu-prefetch-v7'
Set-Location $stage
$gate=Get-Content "$stage\artifacts\PREPROGRAM-VERIFIED.json" -Raw | ConvertFrom-Json
if($gate.status -ne 'PREPROGRAM_PASS'){throw 'missing preprogram gate'}
if((Get-FileHash "$stage\artifacts\mcpu_banked.bit").Hash.ToLower() -ne $gate.bitstream_sha256){throw 'bit hash changed'}
& 'C:\AMDDesignTools\2025.2\Vivado\bin\vivado.bat' -mode batch -source "$stage\program_nodes.tcl" -log "$stage\logs\program-v7.log" -journal "$stage\logs\program-v7.jou" *> "$stage\logs\program-v7-console.log"
if($LASTEXITCODE -ne 0){throw 'JTAG programming failed'}
if(-not (Select-String -Path "$stage\logs\program-v7.log" -SimpleMatch 'End of startup status: HIGH')){throw 'startup not confirmed'}
$exe="$stage\artifacts\mcpu-node-fabric.exe"
& $exe --hardware COM5 "$stage\logs\physical-hardware-raw.jsonl" *> "$stage\logs\physical-hardware.log"
if($LASTEXITCODE -ne 0){throw 'primary hardware failed'}
& $exe --legacy-hardware COM5 "$stage\logs\physical-legacy-hardware-raw.jsonl" *> "$stage\logs\physical-legacy-hardware.log"
if($LASTEXITCODE -ne 0){throw 'legacy hardware failed'}
& $exe --bench-hardware COM5 "$stage\logs\benchmark-raw.jsonl" *> "$stage\logs\benchmark-physical.log"
if($LASTEXITCODE -ne 0){throw 'hardware benchmark failed'}
foreach($f in Get-ChildItem "$stage\examples" -Filter *.mcpu){
 & $exe --run $f.FullName COM5 "$stage\logs\example-$($f.BaseName)-raw.jsonl" *> "$stage\logs\example-$($f.BaseName)-physical.log"
 if($LASTEXITCODE -ne 0){throw "application failed: $($f.Name)"}
 Write-Output "PHYSICAL_EXAMPLE_PASS $($f.Name)"
}
& "$stage\artifacts\lossless.exe" COM5 "$stage\logs\client-lossless-frames.jsonl" *> "$stage\logs\client-lossless.log"
if($LASTEXITCODE -ne 0){throw 'lossless client failed'}
& $exe --run "$stage\cleanup.mcpu" COM5 "$stage\logs\cleanup-raw.jsonl" *> "$stage\logs\cleanup-physical.log"
if($LASTEXITCODE -ne 0){throw 'cleanup failed'}
Write-Output 'ALL_PHYSICAL_CAMPAIGNS_PASS'
