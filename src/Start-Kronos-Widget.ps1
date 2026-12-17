$src = $PSScriptRoot
$port = 18923
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://127.0.0.1:$port/")
$listener.Start()

$profileDir = Join-Path $env:TEMP "KronosProEdgeWidget"
Start-Process "msedge.exe" "--app=http://127.0.0.1:$port/index.html --user-data-dir=`"$profileDir`" --window-size=560,560 --window-position=1300,80"

while ($listener.IsListening) {
    $ctx = $listener.GetContext()
    $reqPath = $ctx.Request.Url.AbsolutePath.TrimStart('/')
    if ([string]::IsNullOrEmpty($reqPath)) { $reqPath = "index.html" }
    $file = Join-Path $src $reqPath
    if (Test-Path $file) {
        $bytes = [System.IO.File]::ReadAllBytes($file)
        $ctx.Response.ContentType = if ($file.EndsWith(".js")) { "application/javascript" } else { "text/html" }
        $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    } else {
        $ctx.Response.StatusCode = 404
    }
    $ctx.Response.Close()
}
