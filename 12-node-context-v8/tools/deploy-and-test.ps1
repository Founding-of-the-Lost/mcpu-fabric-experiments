$ErrorActionPreference='Stop'
$stage='C:\Users\user\AppData\Local\Temp\mcpu-context-v8\candidate11'
Set-Location $stage
if(Test-Path -LiteralPath "$stage\artifacts\PHYSICAL-REJECTED.json"){throw "Known physical rejection; no redeployment"}
$manifestPath=Join-Path $stage 'artifacts\PREPROGRAM-VERIFIED.json'
if(!(Test-Path -LiteralPath $manifestPath)){throw 'Missing completed v8 acceptance manifest'}
$manifest=Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
if($manifest.candidate -ne 11 -or $manifest.mutants_detected -ne 23){throw 'Incorrect acceptance manifest'}
$bit=Join-Path $stage 'artifacts\mcpu_banked.bit'
if((Get-FileHash -LiteralPath $bit -Algorithm SHA256).Hash.ToLower() -ne $manifest.files.'artifacts/mcpu_banked.bit'){throw 'Bitstream binding mismatch'}
foreach($name in @('rtl/fabric_engine.v','rtl/bank_top.v','rtl/mcpu_uart.v','openxc7.xdc')){
 if((Get-FileHash -LiteralPath (Join-Path $stage $name) -Algorithm SHA256).Hash.ToLower() -ne $manifest.files.$name){throw "Changed source $name"}
}
foreach($name in @('mcpu-node-fabric.exe','contexts.exe','lossless.exe','memory-self-test.exe')){
 $key="windows/artifacts/$name"
 if((Get-FileHash -LiteralPath "$stage\artifacts\$name" -Algorithm SHA256).Hash.ToLower() -ne $manifest.files.$key){throw "Changed host binary $name"}
}
if([IO.Ports.SerialPort]::GetPortNames() -notcontains 'COM5'){throw 'Expected UART COM5 unavailable'}
if(Test-Path -LiteralPath "$stage\STOP-REQUESTED"){throw 'User pause requested before next physical stage'}
& 'C:\AMDDesignTools\2025.2\Vivado\bin\vivado.bat' -mode batch -source "$stage\program_nodes.tcl" -log "$stage\logs\program-v8.log" -journal "$stage\logs\program-v8.jou" *> "$stage\logs\program-v8-console.log"
if($LASTEXITCODE -ne 0){throw 'Volatile programming failed'}
if(!(Select-String -LiteralPath "$stage\logs\program-v8.log" -SimpleMatch 'End of startup status: HIGH')){throw 'FPGA startup not confirmed'}
function Run-Oracle([string]$name,[string[]]$arguments){
 if(Test-Path -LiteralPath "$stage\STOP-REQUESTED"){throw 'User pause requested before next physical stage'}
 Write-Output "PHYSICAL_BEGIN $name"
 & "$stage\artifacts\mcpu-node-fabric.exe" @arguments *> "$stage\logs\$name-physical.log"
 if($LASTEXITCODE -ne 0){throw "Physical oracle failed: $name"}
 if(!(Select-String -LiteralPath "$stage\logs\$name-physical.log" -Pattern '^(CAMPAIGN_PASS|SCRIPT_PASS|BENCH_PHYSICAL_PASS|CONTEXT_ADVERSARIAL_PHYSICAL_PASS)\b')){throw "Missing positive oracle marker: $name"}
 Get-Content -LiteralPath "$stage\logs\$name-physical.log" -Tail 1
}
Run-Oracle 'counter-transition-smoke' @('--run',"$stage\examples\counter-transition-smoke.mcpu",'COM5',"$stage\logs\counter-transition-smoke-raw.jsonl")
Run-Oracle 'primary' @('--hardware','COM5',"$stage\logs\primary-raw.jsonl")
Run-Oracle 'legacy' @('--legacy-hardware','COM5',"$stage\logs\legacy-raw.jsonl")
Run-Oracle 'benchmark' @('--bench-hardware','COM5',"$stage\logs\benchmark-raw.jsonl")
Run-Oracle 'context-adversarial' @('--context-hardware','COM5',"$stage\logs\context-adversarial-raw.jsonl")
foreach($name in @('context-safety','context-benchmark','context-dense64','context-routing','context-stress','context-notifications','memory-self-test','routing-sweep','backpressure-resume','sensor-filter','feedback-timer','memory-preparation','prefetch-stop-safety')){
 Run-Oracle $name @('--run',"$stage\examples\$name.mcpu",'COM5',"$stage\logs\$name-raw.jsonl")
}
foreach($name in @('lossless','contexts','memory-self-test')){
 if(Test-Path -LiteralPath "$stage\STOP-REQUESTED"){throw 'User pause requested before next physical stage'}
 & "$stage\artifacts\$name.exe" 'COM5' "$stage\logs\$name-client-results.log" *> "$stage\logs\$name-client-console.log"
 if($LASTEXITCODE -ne 0){throw "Standalone client failed: $name"}
 Get-Content -LiteralPath "$stage\logs\$name-client-console.log" -Tail 1
}
[IO.File]::WriteAllText("$stage\examples\cleanup.mcpu","reset`nquery`n",(New-Object Text.UTF8Encoding($false)))
Run-Oracle 'cleanup' @('--run',"$stage\examples\cleanup.mcpu",'COM5',"$stage\logs\cleanup-raw.jsonl")
Write-Output 'ALL_V8_PHYSICAL_COMMAND_CAMPAIGNS_PASS'