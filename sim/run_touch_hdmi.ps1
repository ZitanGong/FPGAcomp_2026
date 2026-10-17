param(
    [string]$Icarus='',
    [string]$Gowin='C:\Gowin\Gowin_V1.9.12.03_x64\IDE'
)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
if(!$Icarus) { $Icarus=Join-Path (Split-Path $root -Parent) 'tmp/piano-iverilog/bin' }
Push-Location $root
try {
    New-Item -ItemType Directory -Force sim_out | Out-Null
    python tools/gen_touch_hdmi_map.py
    if($LASTEXITCODE) { throw 'Map generation failed' }
    $rtl=(Get-ChildItem src -Recurse -Filter *.v).FullName
    foreach($name in @('tb_i2c_recovery','tb_touch_scan','tb_touch_cdc','tb_touch_heatmap','tb_tmds_reset','tb_touch_top','tb_touch_hdmi')) {
        $models=@('sim/mpr_model.sv')
        if($name -in @('tb_touch_hdmi','tb_touch_top','tb_tmds_reset')) { $models+="$Gowin/simlib/gw5a/prim_sim.v" }
        & "$Icarus/iverilog.exe" -g2012 -s $name -o "sim_out/$name.vvp" @rtl @models "sim/$name.sv"
        if($LASTEXITCODE) { throw "$name compilation failed" }
        & "$Icarus/vvp.exe" "sim_out/$name.vvp" | Tee-Object "sim_out/$name.log"
        if($LASTEXITCODE) { throw "$name failed" }
    }
} finally { Pop-Location }
