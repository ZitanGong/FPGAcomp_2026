# ASCII source for Windows PowerShell 5.1. No Python or installation required.
param([switch]$NoBrowser, [string]$ReadyFile)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$manifest = Get-Content -LiteralPath (Join-Path $root 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($manifest.version -ne 'touch-studio-41.2') { throw 'Wrong package version.' }
$allowed = @{}
foreach ($entry in $manifest.files.PSObject.Properties) {
    $path = [IO.Path]::GetFullPath((Join-Path $root $entry.Name))
    if (-not $path.StartsWith($root + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'Invalid manifest path.' }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing file: $($entry.Name). Extract the entire ZIP first." }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($path))).Replace('-','') } finally { $sha.Dispose() }
    if ($hash -ne $entry.Value) { throw "File mismatch: $($entry.Name). Extract a fresh copy of this ZIP." }
    if ($entry.Name.StartsWith('web/')) { $allowed[$entry.Name.Substring(4)] = $path }
}
$script = [IO.File]::ReadAllText((Join-Path $root 'web/natural35.js'))
if (-not $script.Contains("version:'touch-studio-41.2'")) { throw 'The loaded script is not Touch Studio 41.2.' }
Write-Host 'Verified Touch Studio 41.2 files.' -ForegroundColor Green
Write-Host "Web folder: $(Join-Path $root 'web')"

# Bind a new port; never reuse or stop an existing local web server.
$listener = $null
for ($attempt = 0; $attempt -lt 5; $attempt++) {
    $probe = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    try { $probe.Start(); $port = $probe.LocalEndpoint.Port } finally { $probe.Stop() }
    $candidate = [Net.HttpListener]::new()
    $candidate.Prefixes.Add("http://localhost:$port/")
    try { $candidate.Start(); $listener = $candidate; break } catch { $candidate.Close(); if ($attempt -eq 4) { throw } }
}
$route = '/touch-studio-41.2-' + [Guid]::NewGuid().ToString('N') + '/'
$url = "http://localhost:$port${route}natural35.html"
$mime = @{ '.html'='text/html; charset=utf-8'; '.js'='application/javascript; charset=utf-8'; '.css'='text/css; charset=utf-8'; '.json'='application/json; charset=utf-8'; '.svg'='image/svg+xml'; '.png'='image/png'; '.ico'='image/x-icon' }
try {
    if ($ReadyFile) { @{url=$url;version=$manifest.version;pid=$PID} | ConvertTo-Json | Set-Content -LiteralPath $ReadyFile -Encoding UTF8 }
    Write-Host "Open: $url" -ForegroundColor Cyan
    Write-Host 'Keep this window open. Press Ctrl+C to stop.'
    if (-not $NoBrowser) { Start-Process $url }
    while ($listener.IsListening) {
        $pending = $listener.GetContextAsync()
        while (-not $pending.Wait(200)) { }
        $ctx = $pending.GetAwaiter().GetResult()
        try {
            $ctx.Response.Headers['Cache-Control'] = 'no-store, max-age=0'
            $ctx.Response.Headers['X-Touch-Studio-Version'] = 'touch-studio-41.2'
            $ctx.Response.Headers['X-Content-Type-Options'] = 'nosniff'
            if (-not [Net.IPAddress]::IsLoopback($ctx.Request.RemoteEndPoint.Address)) { $ctx.Response.StatusCode=403; continue }
            if ($ctx.Request.HttpMethod -notin @('GET','HEAD')) { $ctx.Response.StatusCode=405; continue }
            $path = [Uri]::UnescapeDataString($ctx.Request.Url.AbsolutePath)
            if (-not $path.StartsWith($route, [StringComparison]::Ordinal)) { $ctx.Response.StatusCode=404; continue }
            $rel = $path.Substring($route.Length)
            if (-not $rel) { $rel = 'natural35.html' }
            if (-not $allowed.ContainsKey($rel)) { $ctx.Response.StatusCode=404; continue }
            $file = $allowed[$rel]
            $bytes = [IO.File]::ReadAllBytes($file)
            $ext = [IO.Path]::GetExtension($file).ToLowerInvariant()
            $ctx.Response.ContentType = if ($mime.ContainsKey($ext)) { $mime[$ext] } else { 'application/octet-stream' }
            $ctx.Response.ContentLength64 = $bytes.Length
            if ($ctx.Request.HttpMethod -eq 'GET') { $ctx.Response.OutputStream.Write($bytes,0,$bytes.Length) }
        } catch { Write-Warning $_.Exception.Message } finally { $ctx.Response.Close() }
    }
} finally { $listener.Close() }
