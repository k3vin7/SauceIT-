# Private worker for Invoke-GodotCheck.ps1. Never launch an interactive fallback.
$ErrorActionPreference = 'Stop'
[Console]::InputEncoding = [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$job = [Console]::In.ReadToEnd() | ConvertFrom-Json
Add-Type -Path (Join-Path $PSScriptRoot 'RenderDesktop.cs')
try {
    exit [SauceIt.RenderDesktop]::Run($job.engine, $job.directory, $job.arguments, $job.timeout)
} catch {
    [Console]::Error.WriteLine($_.Exception.GetBaseException().ToString())
    exit 1
}
