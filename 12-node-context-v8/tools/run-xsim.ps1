$ErrorActionPreference='Stop'
$stage='C:\Users\user\AppData\Local\Temp\mcpu-context-v8'
New-Item -ItemType Directory -Force -Path "$stage\xsim-candidate5" | Out-Null
Copy-Item -Path "$stage\tests\*.txt" -Destination "$stage\xsim-candidate5"
Set-Location "$stage\xsim-candidate5"
$bin='C:\AMDDesignTools\2025.2\Vivado\bin'
foreach($name in @('nodes','legacy','benchmark','safety','contexts','context_adversarial','context_bench','context_stress','context_fill','context_routing','context_notify')) {
 & "$bin\xvlog.bat" --sv "$stage\rtl\fabric_engine.v" "$stage\tests\tb_$name.sv" *> "$stage\logs\xsim-$name-compile.log"
 if($LASTEXITCODE -ne 0){throw "compile $name"}
 & "$bin\xelab.bat" --timescale 1ns/1ps "tb_$name" -s "test_$name" *> "$stage\logs\xsim-$name-elaborate.log"
 if($LASTEXITCODE -ne 0){throw "elaborate $name"}
 & "$bin\xsim.bat" "test_$name" -runall *> "$stage\logs\xsim-$name.log"
 if($LASTEXITCODE -ne 0){throw "simulate $name"}
 $result=Get-Content -LiteralPath "$stage\logs\xsim-$name.log" -Raw
 if($result -match "(?im)^\s*(Fatal|ERROR):" -or $result -notmatch "(?m)^ALL_[A-Z0-9_]*PASS") {throw "Missing successful completion or fatal assertion: $name"}
 Get-Content "$stage\logs\xsim-$name.log" -Tail 4
}