# v8 bit-exact v7 comparison, full tails, and actual UART-to-audio integration.
param([string]$Icarus='', [string]$Gowin='C:\Gowin\Gowin_V1.9.12.03_x64\IDE')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
if(!$Icarus) { $Icarus=Join-Path (Split-Path $root -Parent) 'tmp/piano-iverilog/bin' }
Push-Location $root
try {
    New-Item -ItemType Directory -Force sim_out | Out-Null
    $rtl=(Get-ChildItem src -Recurse -Filter *.v).FullName
    foreach($name in @('tb_pluck_pipeline','tb_pluck_tail','tb_web_audio_top')) {
        $models=@()
        if($name -eq 'tb_pluck_pipeline') { $models+='sim/reference/voice_v7.v' }
        if($name -eq 'tb_web_audio_top') { $models+="$Gowin/simlib/gw5a/prim_sim.v" }
        & "$Icarus/iverilog.exe" -g2012 -s $name -o "sim_out/${name}_v8.vvp" @rtl @models "sim/$name.sv"
        if($LASTEXITCODE) { throw "$name compilation failed" }
        & "$Icarus/vvp.exe" -i "sim_out/${name}_v8.vvp" | Tee-Object "sim_out/${name}_v8.log"
        if($LASTEXITCODE) { throw "$name failed" }
    }
} finally { Pop-Location }
