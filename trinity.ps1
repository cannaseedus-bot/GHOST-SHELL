param(
    [Parameter(Position=0)]
    [ValidateSet('server', 'repl', 'compile', 'validate')]
    [string]$Mode = 'repl',
    [string]$Manifest = './manifest.xjson',
    [int]$Port = 8080
)

Import-Module ./Kuhul.psm1 -Force
Import-Module ./TrinityShell.psm1 -Force

switch ($Mode) {
    'server' { Start-TrinityServer -ManifestPath $Manifest -Port $Port }
    'repl' { Start-TrinityREPL -ManifestPath $Manifest }
    'compile' {
        $manifestObj = Get-Content $Manifest -Raw | ConvertFrom-Json -AsHashtable
        $shell = [TrinityShell]::new($manifestObj)
        $compiled = @{
            '@compiled' = $true
            '@timestamp' = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
            '@routes' = $shell.Routes.Keys
            '@services' = $shell.Services.Keys
            '@manifest' = $manifestObj
        }
        $outputPath = $Manifest -replace '\.xjson$', '.compiled.json'
        $compiled | ConvertTo-Json -Depth 10 | Out-File $outputPath
        Write-Host "✅ Compiled to: $outputPath" -ForegroundColor Green
    }
    'validate' {
        $manifestObj = Get-Content $Manifest -Raw | ConvertFrom-Json -AsHashtable
        $shell = [TrinityShell]::new($manifestObj)
        Write-Host "✅ Manifest is valid" -ForegroundColor Green
        Write-Host "Name: $($manifestObj.'@identity'.'@name')" -ForegroundColor Cyan
        Write-Host "Routes: $($shell.Routes.Count)" -ForegroundColor Cyan
        Write-Host "Services: $($shell.Services.Count)" -ForegroundColor Cyan
    }
}
