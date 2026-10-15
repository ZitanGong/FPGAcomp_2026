# Tiny static server so the console runs on the http://localhost origin.
#
# Why it is needed: browsers only expose Web Bluetooth / Web Serial in a secure
# context, i.e. https or http://localhost. Opening index.html via file:// is
# refused. Run it from the web folder:
#
#     powershell -ExecutionPolicy Bypass -File .\serve.ps1
#     powershell -ExecutionPolicy Bypass -File .\serve.ps1 -Port 8123
#
# Keep this file pure ASCII: Windows PowerShell 5.1 reads .ps1 as ANSI unless a
# BOM is present, and non-ASCII bytes then break parsing.
param([int]$Port = 8123)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host ""
Write-Host "  console URL : http://localhost:$Port/" -ForegroundColor Cyan
Write-Host "  web root    : $root"
Write-Host "  stop        : Ctrl+C"
Write-Host ""

$py = Get-Command python -ErrorAction SilentlyContinue
if (-not $py) { $py = Get-Command python3 -ErrorAction SilentlyContinue }

if ($py) {
    & $py.Source -m http.server $Port --bind 127.0.0.1 --directory $root
    exit $LASTEXITCODE
}

# No Python found: fall back to the .NET HttpListener. Some restricted
# environments refuse the bind, in which case use python or any static server.
$mime = @{
    '.html' = 'text/html; charset=utf-8'
    '.css'  = 'text/css; charset=utf-8'
    '.js'   = 'application/javascript; charset=utf-8'
    '.json' = 'application/json; charset=utf-8'
    '.png'  = 'image/png'
    '.svg'  = 'image/svg+xml'
    '.ico'  = 'image/x-icon'
    '.txt'  = 'text/plain; charset=utf-8'
    '.hex'  = 'text/plain; charset=utf-8'
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()

try {
    while ($listener.IsListening) {
        $ctx = $listener.GetContext()
        $rel = [Uri]::UnescapeDataString($ctx.Request.Url.AbsolutePath).TrimStart('/')
        if ([string]::IsNullOrEmpty($rel)) { $rel = 'index.html' }

        $full = [System.IO.Path]::GetFullPath((Join-Path $root $rel))
        if (-not $full.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
            $ctx.Response.StatusCode = 403
            $ctx.Response.Close()
            continue
        }

        if (Test-Path -LiteralPath $full -PathType Leaf) {
            $ext   = [System.IO.Path]::GetExtension($full).ToLower()
            $bytes = [System.IO.File]::ReadAllBytes($full)
            if ($mime.ContainsKey($ext)) { $ctx.Response.ContentType = $mime[$ext] }
            else { $ctx.Response.ContentType = 'application/octet-stream' }
            $ctx.Response.ContentLength64 = $bytes.Length
            $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
        } else {
            $ctx.Response.StatusCode = 404
            $msg = [Text.Encoding]::UTF8.GetBytes("404 $rel")
            $ctx.Response.OutputStream.Write($msg, 0, $msg.Length)
        }
        $ctx.Response.Close()
    }
} finally {
    $listener.Stop()
    $listener.Close()
}
