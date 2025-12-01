#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Builds the File Usage Finder application and copies output to the output directory.

.DESCRIPTION
    Runs flutter build windows and copies the resulting executable and dependencies
    to the top-level output directory for easy access.

.PARAMETER Clean
    If specified, performs a clean build by removing build artifacts first.

.EXAMPLE
    .\build.ps1
    
.EXAMPLE
    .\build.ps1 -Clean
#>

param(
    [Parameter(Mandatory=$false)]
    [switch]$Clean
)

Write-Host "Building File Usage Finder..." -ForegroundColor Cyan
Write-Host "=============================" -ForegroundColor Cyan
Write-Host ""

# Clean if requested
if ($Clean) {
    Write-Host "Cleaning build artifacts..." -ForegroundColor Yellow
    flutter clean
    if ($LASTEXITCODE -ne 0) {
        Write-Host "✗ Clean failed" -ForegroundColor Red
        exit 1
    }
    Write-Host "✓ Clean complete" -ForegroundColor Green
    Write-Host ""
}

# Build the Windows application
Write-Host "Building Windows application..." -ForegroundColor Yellow
flutter build windows
if ($LASTEXITCODE -ne 0) {
    Write-Host "✗ Build failed" -ForegroundColor Red
    exit 1
}
Write-Host "✓ Build complete" -ForegroundColor Green
Write-Host ""

# Define paths
$buildDir = "build\\windows\\x64\\runner\\Release"
$outputDir = "output"

# Ensure output directory exists and is empty; we only want the final
# single EXE in here after the build.
if (Test-Path -Path $outputDir) {
    if (Test-Path -Path "$outputDir\\*") {
        Remove-Item -Path "$outputDir\\*" -Recurse -Force
    }
} else {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}

Write-Host "Output directory prepared: $outputDir" -ForegroundColor Cyan

# Create a self-extracting portable EXE using 7-Zip, so distribution can be a
# single .exe that users just run. 7-Zip is only required on the build machine,
# not on target machines.
Write-Host "" 
Write-Host "Creating portable self-extracting EXE..." -ForegroundColor Yellow

$distDir = $outputDir
if (-not (Test-Path -Path $distDir)) {
    New-Item -ItemType Directory -Path $distDir -Force | Out-Null
}

$portableExe = Join-Path $distDir "FileUsageFinder.exe"
$payload7z  = Join-Path $distDir "payload.7z"
$configFile = Join-Path $distDir "7z_config.txt"

# Ensure 7z is available
$sevenZip = Get-Command 7z -ErrorAction SilentlyContinue
if (-not $sevenZip) {
    Write-Host "✗ 7z.exe not found on PATH. Install 7-Zip and ensure '7z' is available to create the portable EXE." -ForegroundColor Red
    Write-Host "  Build output in '$buildDir' is still valid; you can zip or copy that folder manually." -ForegroundColor Yellow
    exit 1
}

# Build the payload archive from the built runner folder
if (Test-Path -Path $payload7z) {
    Remove-Item -Path $payload7z -Force
}

# Let 7-Zip print its own output so any warnings/errors are visible.
& $sevenZip.Path a -y $payload7z "$buildDir\\*"
$zipExitCode = $LASTEXITCODE

# 7-Zip exit codes:
# 0 = no error, 1 = warning (non fatal), 2+ = error.
if (-not (Test-Path -Path $payload7z) -or $zipExitCode -ge 2) {
    Write-Host "✗ Failed to create 7z payload archive (exit code $zipExitCode)" -ForegroundColor Red
    exit 1
}
elseif ($zipExitCode -eq 1) {
    Write-Host "⚠ 7-Zip reported warnings while creating payload archive (exit code 1)." -ForegroundColor Yellow
}

# Create SFX config so the EXE auto-runs FileUsageFinder.exe after extraction
@"
;!@Install@!UTF-8!
Title="File Usage Finder"
RunProgram="file_usage_finder.exe"
GUIMode="2"
;!@InstallEnd@!
"@ | Set-Content -Path $configFile -Encoding UTF8

# Locate the 7-Zip SFX stub (7z.sfx) near the 7z executable or in the standard
# install locations.
$sevenZipDir = Split-Path $sevenZip.Path -Parent
$possibleStubs = @(
    (Join-Path $sevenZipDir "7z.sfx"),
    (Join-Path $sevenZipDir "7zCon.sfx"),
    (Join-Path ${env:ProgramFiles} "7-Zip/7z.sfx"),
    (Join-Path ${env:ProgramFiles(x86)} "7-Zip/7z.sfx")
) | Where-Object { $_ -and (Test-Path -Path $_) }

if (-not $possibleStubs -or $possibleStubs.Count -eq 0) {
    Write-Host "✗ Could not locate 7z.sfx SFX stub. Ensure the full 7-Zip installation is present (with 7z.sfx)." -ForegroundColor Red
    Write-Host "  Build output in '$buildDir' is still valid; you can zip or copy that folder manually." -ForegroundColor Yellow
    exit 1
}

$sfxStub = $possibleStubs[0]

# Assemble the final portable EXE: 7z.sfx + payload.7z + config
if (Test-Path -Path $portableExe) {
    Remove-Item -Path $portableExe -Force
}

# Use cmd.exe copy /b to concatenate binaries reliably
$cmd = "copy /b `"$sfxStub`" + `"$payload7z`" + `"$configFile`" `"$portableExe`" /Y"
cmd /c $cmd | Out-Null

if (-not (Test-Path -Path $portableExe)) {
    Write-Host "✗ Failed to create portable EXE" -ForegroundColor Red
    exit 1
}

# Clean up intermediate files
Remove-Item -Path $payload7z,$configFile -Force -ErrorAction SilentlyContinue

# Optionally stamp the EXE with our custom icon if rcedit is installed.
$iconPath = "file_usage_finder_logo.ico"
$rcedit = $null
if (Test-Path -Path $iconPath) {
    $rcedit = Get-Command rcedit.exe -ErrorAction SilentlyContinue
    if (-not $rcedit) {
        $rcedit = Get-Command rcedit-x64.exe -ErrorAction SilentlyContinue
    }
    if ($rcedit) {
        try {
            & $rcedit.Path $portableExe --set-icon $iconPath
            Write-Host "Applied custom icon to $portableExe using $($rcedit.Name)." -ForegroundColor Green
        } catch {
            Write-Host "Warning: Failed to apply custom icon via rcedit: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    } else {
        Write-Host "Note: rcedit.exe not found; using default SFX icon for $portableExe." -ForegroundColor Yellow
    }
} else {
    Write-Host "Note: Icon file '$iconPath' not found; using default SFX icon." -ForegroundColor Yellow
}

Write-Host "" 
Write-Host "✓ Build complete!" -ForegroundColor Green
Write-Host "Self-contained EXE: $portableExe" -ForegroundColor Cyan
Write-Host "(This single file can be copied to any Windows machine and run; it will self-extract and start FileUsageFinder.)" -ForegroundColor Cyan
