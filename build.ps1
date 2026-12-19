param(
    [Parameter(Mandatory=$true)][string]$Godot,
    [string]$Templates,
    [string]$OutputName = 'Breakwater'
)
$ErrorActionPreference = 'Stop'
if ($OutputName -notmatch '^[A-Za-z0-9_-]+$') { throw "Use a simple output filename." }
$engine = (Get-Command $Godot -CommandType Application).Source
function Invoke-BreakwaterEngine {
    & $engine --headless --path $PSScriptRoot @args
    if ($LASTEXITCODE -ne 0) { throw "Godot command failed ($LASTEXITCODE)" }
}
Push-Location -LiteralPath $PSScriptRoot
try {
    if ((Get-Content -LiteralPath project.godot -Raw) -notmatch '(?m)^config/version="(\d+\.\d+\.\d+)"\r?$') {
        throw 'Expected a major.minor.patch version in project.godot.'
    }
    $version = $Matches[1]
    $latest = Get-Content -LiteralPath CHANGELOG.md | Where-Object { $_ -like '## *' } | Select-Object -First 1
    if (-not $latest -or -not $latest.StartsWith("## [$version] - ")) {
        throw "The newest CHANGELOG.md entry must match game version $version."
    }
    $package = "dist/$OutputName-v$version"
    if ((& $engine --version) -notmatch '^4\.5\.1\.') { throw "Use Godot 4.5.1." }
    New-Item -Path .build,dist,screens -ItemType Directory -Force | Out-Null
    foreach ($folder in @('dist','screens')) {
        $ignoreFile = Join-Path $folder '.gdignore'
        if (-not (Test-Path -LiteralPath $ignoreFile)) {
            New-Item -Path $ignoreFile -ItemType File | Out-Null
        }
    }
    $destination = Join-Path $PSScriptRoot '.build\windows_release_x86_64.exe'
    if ($Templates) {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $archive = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $Templates).Path)
        try {
            $entry = $archive.GetEntry('templates/windows_release_x86_64.exe')
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $destination, $true)
        } finally {
            $archive.Dispose()
        }
    }
    if (-not (Test-Path -LiteralPath $destination)) {
        $installed = Join-Path $env:APPDATA 'Godot\export_templates\4.5.1.stable\windows_release_x86_64.exe'
        if (-not (Test-Path -LiteralPath $installed)) {
            throw "Provide the official Godot 4.5.1 Standard template archive with -Templates."
        }
        Copy-Item -LiteralPath $installed -Destination $destination
    }
    Invoke-BreakwaterEngine --import
    foreach ($test in @('sim_test', 'sight_test', 'ability_test', 'mission_test', 'controller_test', 'input_test', 'orders_test', 'release_test', 'notices')) {
        Invoke-BreakwaterEngine --script "tests/$test.gd"
    }
    Invoke-BreakwaterEngine --export-release Windows "dist/$OutputName.exe"
    Copy-Item -LiteralPath 'README.md', 'CHANGELOG.md', 'BACKLOG.md', 'audio/CREDITS.txt', 'LICENSES.md', 'fonts/OFL-Barlow.txt', 'fonts/OFL-BarlowCondensed.txt' -Destination dist
    $contents = @("dist/$OutputName.exe", 'dist/README.md', 'dist/CHANGELOG.md', 'dist/BACKLOG.md', 'dist/CREDITS.txt', 'dist/LICENSES.md', 'dist/Godot-Licenses.txt', 'dist/OFL-Barlow.txt', 'dist/OFL-BarlowCondensed.txt')
    Compress-Archive -LiteralPath $contents -DestinationPath "$package-Windows.zip" -CompressionLevel Optimal -Force
    # Include import settings, source art and offline generators. Godot rebuilds
    # its own imported cache on the first open of the source package.
    $source = @(Get-ChildItem -File -LiteralPath . | Where-Object {
        $_.Extension -in '.gd', '.uid', '.gdshader', '.godot', '.tscn', '.cfg', '.svg', '.import', '.md', '.ps1'
    } | Select-Object -ExpandProperty FullName)
    $source += @('bump_version.py', 'actors', 'art', 'audio', 'fonts', 'harbor', 'modeling', 'pieces', 'tests')
    Compress-Archive -LiteralPath $source -DestinationPath "$package-Source.zip" -CompressionLevel Optimal -Force
    Get-Item -LiteralPath "$package-Windows.zip","$package-Source.zip"
} finally {
    Pop-Location
}
