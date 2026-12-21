param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'Breakwater'),
    [string]$ProgramsDir = [Environment]::GetFolderPath('Programs'),
    [switch]$CheckOnly
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$source = Split-Path -Parent $PSScriptRoot
$runtime = Join-Path $InstallDir 'Godot.exe'
$binary = 'Godot_v4.5.1-stable_win64.exe'
$archiveHash = 'defccc78669e644861b4247626b01ae362cd9f23975edf19c8bfd2eb1f6a1783'
$binaryHash = 'a829242096d640007de9fa93ea923d0f666d13d6a3b472a0231c820be6dc7627'

function Test-BreakwaterEngine([string]$Path) {
    return ($Path -and (Test-Path -LiteralPath $Path -PathType Leaf) -and
        (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -eq $binaryHash)
}

function Install-BreakwaterEngine {
    if (Test-BreakwaterEngine $runtime) { return }
    $candidates = @($env:BREAKWATER_GODOT, "$HOME\Downloads\$binary\$binary", "$HOME\Downloads\$binary")
    $candidates += (Get-Command 'godot.exe','godot4.exe',$binary -CommandType Application -ErrorAction SilentlyContinue).Source
    foreach ($candidate in $candidates) {
        if (Test-BreakwaterEngine $candidate) {
            Write-Host 'Reusing Godot 4.5.1 Standard.'
            Copy-Item -LiteralPath $candidate -Destination $runtime -Force
            return
        }
    }
    Write-Host 'Downloading Godot 4.5.1 Standard for Windows (73 MB, once)...'
    $temp = Join-Path $InstallDir ([guid]::NewGuid().ToString())
    $zip = "$temp.zip"
    try {
        $url = "https://github.com/godotengine/godot-builds/releases/download/4.5.1-stable/$binary.zip"
        Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $zip -TimeoutSec 300
        if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $archiveHash) {
            throw 'Godot download failed verification. Please retry setup.'
        }
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $archive = [IO.Compression.ZipFile]::OpenRead($zip)
        try {
            [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry($binary), $temp)
        } finally {
            $archive.Dispose()
        }
        Move-Item -LiteralPath $temp -Destination $runtime -Force
    } finally {
        foreach ($file in @($zip,$temp)) {
            if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
        }
    }
}

if (-not [Environment]::Is64BitOperatingSystem) { throw 'Breakwater requires 64-bit Windows.' }
[IO.Directory]::CreateDirectory($InstallDir) | Out-Null
Install-BreakwaterEngine
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'launch.gd') -Destination $InstallDir -Force
Copy-Item -LiteralPath (Join-Path $source 'mark.svg') -Destination $InstallDir -Force
[IO.File]::WriteAllText((Join-Path $InstallDir 'source.txt'), $source)
Write-Host 'Preparing the local Breakwater build. The first run can take a minute...'
$options = @('--setup')
if ($CheckOnly) { $options += '--check-only' }
& $runtime --headless --path $InstallDir --script launch.gd -- @options | Out-Host
if ($LASTEXITCODE -ne 0) { throw "Breakwater setup failed. Check $InstallDir\build.log" }

[IO.Directory]::CreateDirectory($ProgramsDir) | Out-Null
$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut((Join-Path $ProgramsDir 'Breakwater.lnk'))
$shortcut.TargetPath = $runtime
$shortcut.WorkingDirectory = $InstallDir
$shortcut.Arguments = '--headless --path "' + $InstallDir + '" --script launch.gd'
$shortcut.IconLocation = (Join-Path $InstallDir 'Breakwater.ico') + ',0'
$shortcut.Description = 'Build and play the latest local version of Breakwater'
$shortcut.Save()
Write-Host 'Breakwater is ready in the Start menu.'
