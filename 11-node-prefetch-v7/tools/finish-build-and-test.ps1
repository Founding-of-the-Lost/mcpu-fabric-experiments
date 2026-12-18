$ErrorActionPreference='Stop'
$stage='C:\Users\user\AppData\Local\Temp\mcpu-prefetch-v7'
$root='\\<NAS>\share\FPGA\node-prefetch-v7'
$build='\\wsl.localhost\Ubuntu\opt\mcpu-prefetch-v7'
while(-not(Test-Path "$build\artifacts\BUILD-SHA256SUMS")) {
 if(Test-Path "$build\routing.json") {
  $route=Get-Content "$build\routing.json" -Raw | ConvertFrom-Json
  foreach($clock in $route.fmax.PSObject.Properties){if($clock.Value.achieved -lt 50){throw 'final routing missed50MHz; not programming'}}
 }
 Start-Sleep -Seconds 5
}
Write-Output 'FINAL_BUILD_READY'
wsl.exe -d Ubuntu -- python3 /mnt/c/Users/user/AppData/Local/Temp/mcpu-prefetch-v7/tools/audit_resources.py
if($LASTEXITCODE -ne 0){throw 'resource audit failed'}
wsl.exe -d Ubuntu -- bash /mnt/c/Users/user/AppData/Local/Temp/mcpu-prefetch-v7/tools/collect.sh
if($LASTEXITCODE -ne 0){throw 'artifact collection failed'}
& 'C:\Users\user\AppData\Local\Programs\Python\Python313\python.exe' "$stage\tools\verify_build.py" *> "$stage\logs\preprogram-verification.log"
if($LASTEXITCODE -ne 0){throw 'preprogram gate failed'}
Copy-Item "$stage\artifacts\*" "$root\artifacts" -Force
Copy-Item "$stage\logs\*" "$root\logs" -Force
Write-Output 'PREPROGRAM_GATE_PASS_AND_EVIDENCE_SAVED'
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$stage\tools\deploy-and-test.ps1"
if($LASTEXITCODE -ne 0){throw 'physical campaign failed; inspect logs'}
Write-Output 'BUILD_PROGRAM_AND_ALL_PHYSICAL_TESTS_COMPLETE'