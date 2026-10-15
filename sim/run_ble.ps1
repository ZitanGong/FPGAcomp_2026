# 蓝牙链路层仿真：收帧解析、CRC、命令分发、上行遥测组帧。
# 用法： powershell -ExecutionPolicy Bypass -File .\sim\run_ble.ps1
param([string]$Icarus='')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
if(!$Icarus) { $Icarus=Join-Path (Split-Path $root -Parent) 'tmp/piano-iverilog/bin' }
Push-Location $root
try {
    New-Item -ItemType Directory -Force sim_out | Out-Null
    & "$Icarus/iverilog.exe" -g2012 -s tb_ble_link -o sim_out/ble_link.vvp `
        src/uart/uart_rx.v src/uart/uart_tx.v src/uart/ble_link.v sim/tb_ble_link.sv
    if($LASTEXITCODE) { throw 'Icarus 编译失败' }
    & "$Icarus/vvp.exe" sim_out/ble_link.vvp
    if($LASTEXITCODE) { throw '蓝牙链路测试失败' }
} finally {
    Pop-Location
}
