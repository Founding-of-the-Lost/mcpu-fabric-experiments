param([string]$Port='COM5',[switch]$Hardware)
$ErrorActionPreference='Stop'
$project=Join-Path $PSScriptRoot 'Cargo.toml'
$cargo=Join-Path $env:USERPROFILE '.cargo\bin\cargo.exe'
$rustup=Join-Path $env:USERPROFILE '.cargo\bin\rustup.exe'
& $cargo fmt --manifest-path $project -- --check
if($LASTEXITCODE -ne 0){throw 'Formatting check failed'}
& $cargo clippy --manifest-path $project --all-targets -- -D warnings
if($LASTEXITCODE -ne 0){throw 'Strict Clippy failed'}
$toolchain='1.78.0-x86_64-pc-windows-gnu'
$sysroot=& $rustup run $toolchain rustc --print sysroot
if($LASTEXITCODE -ne 0){throw 'Existing GNU toolchain required'}
$linker=Join-Path $sysroot 'lib\rustlib\x86_64-pc-windows-gnu\bin\rust-lld.exe'
$priorFlags=$env:RUSTFLAGS
try{
 $env:RUSTFLAGS="-C linker=$linker -C linker-flavor=ld.lld -C target-cpu=native"
 & $cargo "+$toolchain" test --manifest-path $project
 if($LASTEXITCODE -ne 0){throw 'Unit tests failed'}
 & $cargo "+$toolchain" build --release --manifest-path $project
 if($LASTEXITCODE -ne 0){throw 'Release build failed'}
 if($Hardware){
  & (Join-Path $PSScriptRoot 'target\release\mcpu-hardware-check.exe') $Port
  if($LASTEXITCODE -ne 0){throw 'Hardware check failed'}
 }
}finally{$env:RUSTFLAGS=$priorFlags}
