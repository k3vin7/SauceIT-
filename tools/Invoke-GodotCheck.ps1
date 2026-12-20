#requires -Version 7.0
# Logic checks are headless. -Render only creates a window on a private desktop.
[CmdletBinding(DefaultParameterSetName='Logic')]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^(?!-).+\.gd$')]
    [string] $Script,
    [Parameter(ParameterSetName='Logic')]
    [switch] $CheckOnly,
    [Parameter(Mandatory, ParameterSetName='Graphics')]
    [switch] $Render,
    [Parameter(ParameterSetName='Graphics')]
    [ValidateRange(1, 3600)]
    [int] $TimeoutSeconds = 120,
    [Parameter(ParameterSetName='Graphics')]
    [ValidateRange(0, 240)]
    [int] $FixedFps = 0,
    [string[]] $ScriptArgs = @(),
    [string] $GodotPath = "$HOME/AppData/Local/Programs/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe"
)

$ErrorActionPreference = 'Stop'
$info = [System.Diagnostics.ProcessStartInfo]::new()
$info.FileName = (Get-Item -LiteralPath $GodotPath).FullName
$info.WorkingDirectory = Split-Path -Parent $PSScriptRoot
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.RedirectStandardOutput = $true
$info.RedirectStandardError = $true
$cache = [System.IO.Directory]::CreateDirectory((Join-Path $info.WorkingDirectory '.godot'))
$log = Join-Path $cache.FullName "agent-check-$([System.IO.Path]::GetFileNameWithoutExtension($Script)).log"
if ($Render) {
    if (-not $IsWindows) { throw 'Isolated rendering requires Windows. No window was opened.' }
    # The console shim starts a second process. Start the actual engine directly
    # so that its first window and all subsequent dialogs use our desktop.
    $engine = (Get-Item -LiteralPath ($info.FileName -replace '_console\.exe$', '.exe')).FullName
    $source = $Script.Replace('\', '/')
    if ($source -notmatch '^res://') {
        if (-not [IO.Path]::IsPathRooted($source)) {
            $source = Join-Path $info.WorkingDirectory $source
        }
        $source = (Get-Item -LiteralPath $source).FullName.Replace('\', '/')
    }
    if ($source -match '["\r\n]') { throw 'Invalid script path.' }
    $launch = Join-Path $cache.FullName "agent-render-$PID.gd"
    $log = Join-Path $cache.FullName "agent-render-$PID.log"
    # Preserve the requested SceneTree's lifecycle and user arguments. Set the
    # no-focus flag before the capture script can add the game to the tree.
    $entry = @"
extends "$source"

func _initialize() -> void:
    DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
    DisplayServer.window_set_size(Vector2i(1280, 720))
    root.mode = Window.MODE_WINDOWED
    root.unfocusable = true
    DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
    if not DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS):
        push_error("Render window refused the no-focus flag.")
        quit(2)
        return
    super._initialize()
"@
    [IO.File]::WriteAllText($launch, $entry)
    [IO.File]::WriteAllText($log, '')
    $arguments = @('--windowed', '--single-window', '--audio-driver', 'Dummy', '--path', '.',
                   '--log-file', $log, '--resolution', '1280x720', '--script', $launch)
    if ($FixedFps) { $arguments += @('--fixed-fps', "$FixedFps") }
    if ($ScriptArgs.Count) { $arguments += @('--') + $ScriptArgs }
    # Only this disposable, windowless worker attaches to a noninteractive
    # station. The calling shell stays connected to its own desktop.
    $info.FileName = Join-Path $PSHOME 'pwsh.exe'
    $info.RedirectStandardInput = $true
    $info.StandardInputEncoding = [Text.UTF8Encoding]::new($false)
    $info.StandardErrorEncoding = $info.StandardInputEncoding
    $info.StandardOutputEncoding = $info.StandardInputEncoding
    $worker = Join-Path $PSScriptRoot 'isolated_render/Start-Render.ps1'
    foreach ($argument in @('-NoLogo', '-NoProfile', '-NonInteractive', '-File', $worker)) {
        $info.ArgumentList.Add($argument)
    }
    $job = @{engine=$engine; directory=$info.WorkingDirectory; arguments=$arguments; timeout=$TimeoutSeconds}
    try {
        $child = [System.Diagnostics.Process]::Start($info)
        $stdout = $child.StandardOutput.ReadToEndAsync()
        $stderr = $child.StandardError.ReadToEndAsync()
        $child.StandardInput.WriteLine(($job | ConvertTo-Json -Compress))
        $child.StandardInput.Close()
        $child.WaitForExit()
        $stdout.GetAwaiter().GetResult()
        $errors = $stderr.GetAwaiter().GetResult()
        if ($errors) { [Console]::Error.Write($errors) }
        if ($child.ExitCode -ne 0) { throw "Isolated Godot exited with code $($child.ExitCode)." }
    } finally {
        if ($child) { $child.Dispose() }
        Get-Content -LiteralPath $log
        [IO.File]::Delete($launch)
    }
    return
}
foreach ($argument in @('--headless', '--audio-driver', 'Dummy', '--path', '.', '--log-file', $log)) {
    $info.ArgumentList.Add($argument)
}
if ($CheckOnly) { $info.ArgumentList.Add('--check-only') }
$info.ArgumentList.Add('--script')
$info.ArgumentList.Add($Script)
if ($ScriptArgs.Count) {
    $info.ArgumentList.Add('--')
    foreach ($argument in $ScriptArgs) { $info.ArgumentList.Add($argument) }
}

$process = [System.Diagnostics.Process]::Start($info)
try {
    $stdout = $process.StandardOutput.ReadToEndAsync()
    $stderr = $process.StandardError.ReadToEndAsync()
    $process.WaitForExit()
    $stdout.GetAwaiter().GetResult()
    $errors = $stderr.GetAwaiter().GetResult()
    if ($errors) { [Console]::Error.Write($errors) }
    if ($process.ExitCode -ne 0) { throw "Godot exited with code $($process.ExitCode)." }
} finally {
    $process.Dispose()
}
