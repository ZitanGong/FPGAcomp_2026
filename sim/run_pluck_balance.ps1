# v9 synth routing/other-timbre equivalence and UART -> external I2S smoke.
param([string]$Icarus='', [string]$Gowin='C:\Gowin\Gowin_V1.9.12.03_x64\IDE')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
if(!$Icarus) { $Icarus=Join-Path (Split-Path $root -Parent) 'tmp/piano-iverilog/bin' }
Push-Location $root
try {
    New-Item -ItemType Directory -Force sim_out | Out-Null
    $rtl=(Get-ChildItem src -Recurse -Filter *.v).FullName
    foreach($name in @('tb_pluck_balance','tb_web_audio_top')) {
        $extra=if($name -eq 'tb_pluck_balance') { @('sim/reference/synth21_v8.v') }
               else { @("$Gowin/simlib/gw5a/prim_sim.v") }
        & "$Icarus/iverilog.exe" -g2012 -s $name -o "sim_out/${name}_v9.vvp" @rtl @extra "sim/$name.sv"
        if($LASTEXITCODE) { throw "$name compilation failed" }
        & "$Icarus/vvp.exe" -i "sim_out/${name}_v9.vvp" | Tee-Object "sim_out/${name}_v9.log"
        if($LASTEXITCODE) { throw "$name failed" }
    }
} finally { Pop-Location }
