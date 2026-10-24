param(
    [string]$Icarus='',
    [string]$Gowin='C:\Gowin\Gowin_V1.9.12.03_x64\IDE'
)
# HDMI serializer reset regression (2026-10-21).
# tb_hdmi_reset_repair  : power-up state, post-lock release latency, phase
#                         sweep, direct asynchronous release sweep, PLL lock
#                         loss/re-lock, repeated resets, control symbols.
# tb_tmds_reset         : the original 24-phase three-lane word alignment check.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
if(!$Icarus) { $Icarus=Join-Path (Split-Path $root -Parent) 'tmp/piano-iverilog/bin' }
Push-Location $root
try {
    New-Item -ItemType Directory -Force sim_out/hdmi_reset | Out-Null
    $prim="$Gowin/simlib/gw5a/prim_sim.v"
    $src=@('src/clock/reset_sync.v','src/hdmi/dvi-tx/dvi_tx_tmds_phy.v','src/hdmi/dvi-tx/dvi_tx_tmds_enc.v')
    foreach($name in @('tb_hdmi_reset_repair','tb_tmds_reset')) {
        & "$Icarus/iverilog.exe" -g2012 -s $name -o "sim_out/hdmi_reset/$name.vvp" @src $prim "sim/$name.sv"
        if($LASTEXITCODE) { throw "$name compilation failed" }
        & "$Icarus/vvp.exe" -i "sim_out/hdmi_reset/$name.vvp" | Tee-Object "sim_out/hdmi_reset/$name.log"
        if($LASTEXITCODE) { throw "$name failed" }
    }
} finally { Pop-Location }
