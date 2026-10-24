param(
    [string]$Icarus='',
    [string]$Gowin='C:\Gowin\Gowin_V1.9.12.03_x64\IDE',
    [int]$TouchBusHz=200000
)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
if(!$Icarus) { $Icarus=Join-Path (Split-Path $root -Parent) 'tmp/piano-iverilog/bin' }
Push-Location $root
try {
    New-Item -ItemType Directory -Force sim_out | Out-Null
    New-Item -ItemType Directory -Force sim_out/touch_integration_v11 | Out-Null
    python tools/gen_touch_hdmi_map.py
    if($LASTEXITCODE) { throw 'Map generation failed' }
    $rtl=(Get-ChildItem src -Recurse -Filter *.v).FullName
    foreach($name in @('tb_i2c_recovery','tb_touch_scan','tb_touch_fast_scan','tb_touch_scan_timing','tb_touch_cdc','tb_touch_heatmap','tb_tmds_reset','tb_touch_top','tb_touch_hdmi')) {
        $models=@('sim/mpr_model.sv')
        $testParameters=@()
        if($name -in @('tb_touch_scan','tb_touch_fast_scan')) {
            $testClkHz=[Math]::Max(4000000,40*$TouchBusHz)
            $testParameters+="-P$name.CLK_HZ=$testClkHz"
            $testParameters+="-P$name.BUS_HZ=$TouchBusHz"
        } elseif($name -eq 'tb_i2c_recovery') {
            $testParameters+="-P$name.BUS_HZ=$TouchBusHz"
        } elseif($name -eq 'tb_touch_scan_timing') {
            $testParameters+="-P$name.BUS_HZ=$TouchBusHz"
            if($TouchBusHz -gt 100000) {
                $testParameters+="-P$name.REFERENCE_BUS_HZ=100000"
                $testParameters+="-P$name.REFERENCE_FAST_READ=1"
            }
        }
        if($name -in @('tb_touch_hdmi','tb_touch_top','tb_tmds_reset')) { $models+="$Gowin/simlib/gw5a/prim_sim.v" }
        & "$Icarus/iverilog.exe" -g2012 -s $name -o "sim_out/$name.vvp" @rtl @models @testParameters "sim/$name.sv"
        if($LASTEXITCODE) { throw "$name compilation failed" }
        & "$Icarus/vvp.exe" -i "sim_out/$name.vvp" | Tee-Object "sim_out/$name.log"
        if($LASTEXITCODE) { throw "$name failed" }
    }
} finally { Pop-Location }
