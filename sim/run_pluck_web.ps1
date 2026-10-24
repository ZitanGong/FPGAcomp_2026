# Plucked-string tails and remote keyboard regressions. Pure ASCII for PS 5.1.
param([string]$Icarus='', [string]$Gowin='C:\Gowin\Gowin_V1.9.12.03_x64\IDE', [switch]$ReleaseOnly)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
if(!$Icarus) { $Icarus=Join-Path (Split-Path $root -Parent) 'tmp/piano-iverilog/bin' }
Push-Location $root
try {
    New-Item -ItemType Directory -Force sim_out | Out-Null
    New-Item -ItemType Directory -Force reports | Out-Null
    if(!$ReleaseOnly) {
        node sim/test_manual_keyboard.cjs
        if($LASTEXITCODE) { throw 'Manual keyboard tests failed' }
    }
    $rtl=(Get-ChildItem src -Recurse -Filter *.v).FullName
    $tests=if($ReleaseOnly) { @('tb_pluck_tail','tb_web_audio_top') } else {
        @('tb_ble_link','tb_pluck_tail','tb_web_audio_top','tb_tmds_reset','tb_bend_pipeline','tb_quality','tb_i2s')
    }
    foreach($name in $tests) {
        $models=@()
        if($name -in @('tb_web_audio_top','tb_tmds_reset')) { $models+="$Gowin/simlib/gw5a/prim_sim.v" }
        & "$Icarus/iverilog.exe" -g2012 -s $name -o "sim_out/$name.vvp" @rtl @models "sim/$name.sv"
        if($LASTEXITCODE) { throw "$name compilation failed" }
        & "$Icarus/vvp.exe" -i "sim_out/$name.vvp" | Tee-Object "sim_out/$name.log"
        if($LASTEXITCODE) { throw "$name failed" }
    }
} finally { Pop-Location }
