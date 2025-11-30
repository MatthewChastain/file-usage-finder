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
$buildDir = "build\windows\x64\runner\Release"
$outputDir = "output"
$originalExeName = "file_usage_finder.exe"
$exeName = "FileUsageFinder.exe"

# Ensure output directory exists
if (-not (Test-Path -Path $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}

# Copy the entire Release directory contents to output
Write-Host "Copying build artifacts to output directory..." -ForegroundColor Yellow
try {
    # Remove old files in output directory
    if (Test-Path -Path "$outputDir\*") {
        Remove-Item -Path "$outputDir\*" -Recurse -Force
    }
    
    # Copy all files from Release to output
    Copy-Item -Path "$buildDir\*" -Destination $outputDir -Recurse -Force

    # Rename the executable in the output directory to the desired name
    $originalExePath = Join-Path $outputDir $originalExeName
    $exePath = Join-Path $outputDir $exeName
    if (Test-Path -Path $originalExePath) {
        Rename-Item -Path $originalExePath -NewName $exeName -Force
    }
    
    Write-Host "✓ Files copied successfully" -ForegroundColor Green
    Write-Host ""
    Write-Host "Output location: $outputDir" -ForegroundColor Cyan
    Write-Host "Executable: $outputDir\$exeName" -ForegroundColor Cyan
    
    # Display file info
    if (Test-Path -Path $exePath) {
        $fileInfo = Get-Item $exePath
        Write-Host ""
        Write-Host "Executable size: $([math]::Round($fileInfo.Length / 1MB, 2)) MB" -ForegroundColor White
        Write-Host "Last modified: $($fileInfo.LastWriteTime)" -ForegroundColor White
    }
}
catch {
    Write-Host "✗ Error copying files: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "✓ Build complete!" -ForegroundColor Green
Write-Host "Run the app with: .\output\$exeName" -ForegroundColor Cyan
