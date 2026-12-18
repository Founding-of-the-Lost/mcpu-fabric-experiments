$ErrorActionPreference='Stop'
$stage='C:\Users\user\AppData\Local\Temp\mcpu-prefetch-v7'
Set-Location "$stage\tests"
$bin='C:\AMDDesignTools\2025.2\Vivado\bin'
foreach($name in @('nodes','legacy','benchmark','safety','prefetch')) {
 & "$bin\xvlog.bat" --sv "$stage\rtl\fabric_engine.v" "$stage\tests\tb_$name.sv" *> "$stage\logs\xsim-$name-compile.log"
 if($LASTEXITCODE -ne 0){throw "compile $name"}
 & "$bin\xelab.bat" --timescale 1ns/1ps "tb_$name" -s "test_$name" *> "$stage\logs\xsim-$name-elaborate.log"
 if($LASTEXITCODE -ne 0){throw "elaborate $name"}
 & "$bin\xsim.bat" "test_$name" -runall *> "$stage\logs\xsim-$name.log"
 if($LASTEXITCODE -ne 0){throw "simulate $name"}
 Get-Content "$stage\logs\xsim-$name.log" -Tail 4
}