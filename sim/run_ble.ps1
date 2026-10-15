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
    $testOutput = & "$Icarus/vvp.exe" sim_out/ble_link.vvp
    $testOutput | Write-Output
    if($LASTEXITCODE -or ($testOutput -join "`n") -notmatch 'PASS tb_ble_link' -or ($testOutput -join "`n") -match 'FAIL|FATAL') { throw 'BLE link test failed' }
    & "$Icarus/iverilog.exe" -g2012 -s tb_event_fifo -o sim_out/event_fifo.vvp `
        src/uart/uart_rx.v src/uart/uart_tx.v src/uart/ble_link.v sim/tb_event_fifo.sv
    if($LASTEXITCODE) { throw 'FIFO compilation failed' }
    $fifoOutput = & "$Icarus/vvp.exe" sim_out/event_fifo.vvp
    $fifoOutput | Write-Output
    if($LASTEXITCODE -or ($fifoOutput -join "`n") -notmatch 'PASS tb_event_fifo' -or ($fifoOutput -join "`n") -match 'FAIL|FATAL') { throw 'FIFO test failed' }
} finally {
    Pop-Location
}
