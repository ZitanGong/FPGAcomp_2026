param([string]$Icarus='')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
if(!$Icarus) { $Icarus=Join-Path (Split-Path $root -Parent) 'tmp/piano-iverilog/bin' }
Push-Location $root
try {
    New-Item -ItemType Directory -Force sim_out | Out-Null
    $rtl=(Get-ChildItem src -Recurse -Filter *.v).FullName
    & "$Icarus/iverilog.exe" -g2012 -s tb_bend_pipeline -o sim_out/bend_pipeline.vvp @rtl sim/tb_bend_pipeline.sv
    if($LASTEXITCODE) { throw 'Bend test compilation failed' }
    & "$Icarus/vvp.exe" sim_out/bend_pipeline.vvp
    if($LASTEXITCODE) { throw 'Bend test failed' }
} finally { Pop-Location }
