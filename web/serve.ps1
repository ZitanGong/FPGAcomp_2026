# 本地静态服务器：让控制台跑在 http://localhost 这个安全上下文里
#
# 用法（在 web 目录下）：
#     powershell -ExecutionPolicy Bypass -File .\serve.ps1
#     powershell -ExecutionPolicy Bypass -File .\serve.ps1 -Port 8123
#
# 之所以需要它：浏览器只在 https 或 http://localhost 下才允许调用
# Web Bluetooth / Web Serial，直接双击 index.html（file://）会被拒绝。
param([int]$Port = 8123)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

$py = Get-Command python -ErrorAction SilentlyContinue
if (-not $py) { $py = Get-Command python3 -ErrorAction SilentlyContinue }

if ($py) {
    Write-Host ""
    Write-Host "  控制台地址: http://localhost:$Port/" -ForegroundColor Cyan
    Write-Host "  根目录    : $root"
    Write-Host "  停止      : Ctrl+C"
    Write-Host ""
    & $py.Source -m http.server $Port --bind 127.0.0.1 --directory $root
    exit $LASTEXITCODE
}

# 没有 Python 时用 .NET 自带的 HttpListener（部分受限环境会拒绝绑定，
# 这时请改用 python 或任意静态服务器）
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

Write-Host ""
Write-Host "  控制台地址: http://localhost:$Port/" -ForegroundColor Cyan
Write-Host "  根目录    : $root"
Write-Host "  停止      : Ctrl+C"
Write-Host ""

try {
    while ($listener.IsListening) {
        $ctx = $listener.GetContext()
        $rel = [Uri]::UnescapeDataString($ctx.Request.Url.AbsolutePath).TrimStart('/')
        if ([string]::IsNullOrEmpty($rel)) { $rel = 'index.html' }

        $full = [System.IO.Path]::GetFullPath((Join-Path $root $rel))
        if (-not $full.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
            $ctx.Response.StatusCode = 403; $ctx.Response.Close(); continue
        }

        if (Test-Path -LiteralPath $full -PathType Leaf) {
            $ext  = [System.IO.Path]::GetExtension($full).ToLower()
            $bytes = [System.IO.File]::ReadAllBytes($full)
            $ctx.Response.ContentType = $(if ($mime.ContainsKey($ext)) { $mime[$ext] } else { 'application/octet-stream' })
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
