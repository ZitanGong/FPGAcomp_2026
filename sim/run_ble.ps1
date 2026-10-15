# BLE/UART link-layer test: frame parsing, CRC, command dispatch, telemetry.
# Usage: powershell -ExecutionPolicy Bypass -File .\sim\run_ble.ps1
#
# Keep this file pure ASCII: Windows PowerShell 5.1 reads .ps1 as ANSI unless a
# BOM is present, and non-ASCII bytes then break parsing.
param([string]$Icarus='')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
if(!$Icarus) { $Icarus=Join-Path (Split-Path $root -Parent) 'tmp/piano-iverilog/bin' }
Push-Location $root
try {
    New-Item -ItemType Directory -Force sim_out | Out-Null
    & "$Icarus/iverilog.exe" -g2012 -s tb_ble_link -o sim_out/ble_link.vvp `
        src/uart/uart_rx.v src/uart/uart_tx.v src/uart/ble_link.v sim/tb_ble_link.sv
    if($LASTEXITCODE) { throw 'Icarus compilation failed' }
    & "$Icarus/vvp.exe" sim_out/ble_link.vvp
    if($LASTEXITCODE) { throw 'BLE link test failed' }
} finally {
    Pop-Location
}
