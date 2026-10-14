param([string]$Icarus='', [string]$Python='python')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
if(!$Icarus) { $Icarus=Join-Path (Split-Path $root -Parent) 'tmp/piano-iverilog/bin' }
Push-Location $root
try {
    New-Item -ItemType Directory -Force sim_out | Out-Null
    & "$Icarus/iverilog.exe" -g2012 -s tb_piano_modal -o sim_out/piano_modal.vvp src/synth/piano_modal.v sim/tb_piano_modal.sv
    if($LASTEXITCODE) { throw 'Icarus compilation failed' }
    & "$Icarus/vvp.exe" sim_out/piano_modal.vvp
    if($LASTEXITCODE) { throw 'Piano RTL test failed' }
    & $Python tools/verify_piano_rtl.py
    if($LASTEXITCODE) { throw 'Bit-exact comparison failed' }
    $rtl=(Get-ChildItem src -Recurse -Filter *.v).FullName
    & "$Icarus/iverilog.exe" -g2012 -s tb_piano_polyphony -o sim_out/piano_polyphony.vvp @rtl sim/tb_piano_polyphony.sv
    if($LASTEXITCODE) { throw 'Polyphonic test compilation failed' }
    & "$Icarus/vvp.exe" sim_out/piano_polyphony.vvp
    if($LASTEXITCODE) { throw 'Polyphonic RTL test failed' }
    & "$Icarus/iverilog.exe" -g2012 -s tb_piano_registers -o sim_out/piano_registers.vvp @rtl sim/tb_piano_registers.sv
    if($LASTEXITCODE) { throw 'Register test compilation failed' }
    & "$Icarus/vvp.exe" sim_out/piano_registers.vvp
    if($LASTEXITCODE) { throw 'Register RTL test failed' }
    & $Python tools/verify_piano_registers.py
    if($LASTEXITCODE) { throw 'Register comparison failed' }
    & "$Icarus/iverilog.exe" -g2012 -s tb_piano_hybrid -o sim_out/piano_hybrid.vvp src/synth/piano_modal.v sim/tb_piano_hybrid.sv
    if($LASTEXITCODE) { throw 'Hybrid test compilation failed' }
    & "$Icarus/vvp.exe" sim_out/piano_hybrid.vvp
    if($LASTEXITCODE) { throw 'Hybrid RTL test failed' }
} finally { Pop-Location }
