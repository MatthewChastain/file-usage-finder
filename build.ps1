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

# Ensure 7z is available (prefer repo-local copy in .tools\7zip)
$sevenZipPath = $null

$repoRoot = Get-Location
$sevenZipDirLocal = Join-Path $repoRoot ".tools\7zip"
$sevenZipLocal = Join-Path $sevenZipDirLocal "7z.exe"

if (Test-Path -Path $sevenZipLocal) {
    # Use vendored 7-Zip from .tools if present
    $sevenZipPath = $sevenZipLocal
} else {
    # Fallback to system-installed 7z on PATH
    $sevenZipCmd = Get-Command 7z -ErrorAction SilentlyContinue
    if ($sevenZipCmd) {
        $sevenZipPath = $sevenZipCmd.Path
    }
}

if (-not $sevenZipPath) {
    Write-Host "✗ 7z.exe not found." -ForegroundColor Red
    Write-Host "  Either install 7-Zip so '7z' is on PATH, or place 7z.exe at '.tools\\7zip\\7z.exe'." -ForegroundColor Yellow
    Write-Host "  Build output in '$buildDir' is still valid; you can zip or copy that folder manually." -ForegroundColor Yellow
    exit 1
}

# Build the payload archive from the built runner folder
if (Test-Path -Path $payload7z) {
    Remove-Item -Path $payload7z -Force
}

# Let 7-Zip print its own output so any warnings/errors are visible.
# Use Push-Location so 7-Zip runs inside the build output folder. This avoids
# odd path resolution issues where 7-Zip would scan `build\` and report
# warnings even though the deeper folder exists.

# Absolute path for the payload archive so 7-Zip can write to it even after
# we change the working directory.
$payload7zAbsolute = Join-Path (Get-Location) $payload7z

Push-Location $buildDir
try {
    & $sevenZipPath a -y $payload7zAbsolute *
    $zipExitCode = $LASTEXITCODE
}
finally {
    Pop-Location
}

# 7-Zip exit codes:
# 0 = no error, 1 = warning (non fatal), 2+ = error.
if (-not (Test-Path -Path $payload7z) -or $zipExitCode -ge 2) {
    Write-Host "✗ Failed to create 7z payload archive (exit code $zipExitCode)" -ForegroundColor Red
    exit 1
}
elseif ($zipExitCode -eq 1) {
    Write-Host "⚠ 7-Zip reported warnings while creating payload archive (exit code 1)." -ForegroundColor Yellow
}

# Create SFX config so the EXE auto-runs FileUsageFinder.exe after extraction.
# We rely on the 7zSD.sfx (installer) stub, which always extracts to a temporary
# directory, runs the program, and then cleans up the temp files.
@"
;!@Install@!UTF-8!
Title="File Usage Finder"
RunProgram="file_usage_finder.exe"
Progress="no"
GUIMode="2"
;!@InstallEnd@!
"@ | Set-Content -Path $configFile -Encoding UTF8

# Locate the 7-Zip SFX stub. Prefer the installer SFX module (7zSD.sfx / 7zS2.sfx),
# which extracts to a temp folder, runs the specified program, and then cleans up
# the temp files.
#
# If the installer stub is not available system-wide, download the LZMA SDK
# into .tools/lzma-sdk and use the SFX module from there. This keeps the build
# self-contained and avoids requiring the user to manually install the SDK.

$toolsRoot   = Join-Path (Get-Location) ".tools"
$lzmaSdkDir  = Join-Path $toolsRoot "lzma-sdk"
$lzmaSdkBin  = Join-Path $lzmaSdkDir "bin"
$lzmaArchive = Join-Path $lzmaSdkDir "lzma-sdk.7z"

# Ensure we have a local installer SFX stub from the LZMA SDK.
$localInstallerStub = $null
$needDownload = -not (Test-Path -Path $lzmaSdkDir) -or
                -not (Get-ChildItem -Path $lzmaSdkDir -Recurse -Filter "7z*.sfx" -ErrorAction SilentlyContinue)

if ($needDownload) {
    try {
        if (-not (Test-Path -Path $lzmaSdkDir)) {
            New-Item -ItemType Directory -Path $lzmaSdkDir -Force | Out-Null
        }

        $lzmaUrl = "https://www.7-zip.org/a/lzma2501.7z"  # LZMA SDK containing 7zSD.sfx
        Write-Host "Downloading LZMA SDK (for installer SFX stub)..." -ForegroundColor Yellow
        Invoke-WebRequest -Uri $lzmaUrl -OutFile $lzmaArchive -UseBasicParsing

        Write-Host "Extracting LZMA SDK..." -ForegroundColor Yellow
        & $sevenZip.Path x -y $lzmaArchive "-o$lzmaSdkDir"
        if ($LASTEXITCODE -ne 0) {
            Write-Host "Warning: Failed to extract LZMA SDK (exit code $LASTEXITCODE)." -ForegroundColor Yellow
        }
    } catch {
        Write-Host "Warning: Unable to download or extract LZMA SDK: $($_.Exception.Message)" -ForegroundColor Yellow
    }
}

# Try to locate an installer SFX stub under the LZMA SDK tree.
if (Test-Path -Path $lzmaSdkDir) {
    $stub = Get-ChildItem -Path $lzmaSdkDir -Recurse -Filter "7zSD.sfx" -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $stub) {
        $stub = Get-ChildItem -Path $lzmaSdkDir -Recurse -Filter "7zS*.sfx" -ErrorAction SilentlyContinue | Select-Object -First 1
    }
    if ($stub) {
        $localInstallerStub = $stub.FullName
    }
}

$sevenZipDir = Split-Path $sevenZipPath -Parent
$possibleStubs = @(
    # Highest priority: locally downloaded installer stub under .tools
    $localInstallerStub,

    # Installer stubs that might exist next to system 7-Zip
    (Join-Path $sevenZipDir "7zSD.sfx"),
    (Join-Path $sevenZipDir "7zS2.sfx"),
    (Join-Path $sevenZipDir "7zS.sfx"),
    (Join-Path ${env:ProgramFiles} "7-Zip/7zSD.sfx"),
    (Join-Path ${env:ProgramFiles} "7-Zip/7zS2.sfx"),
    (Join-Path ${env:ProgramFiles} "7-Zip/7zS.sfx"),
    (Join-Path ${env:ProgramFiles(x86)} "7-Zip/7zSD.sfx"),
    (Join-Path ${env:ProgramFiles(x86)} "7-Zip/7zS2.sfx"),
    (Join-Path ${env:ProgramFiles(x86)} "7-Zip/7zS.sfx"),

    # Fallback to basic GUI/console SFX modules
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
Write-Host "Using SFX stub: $sfxStub" -ForegroundColor Cyan

# Optionally apply a custom icon by stamping a *copy* of the SFX stub before
# we append the config + archive. This avoids touching the final EXE, so the
# appended 7z archive remains intact.
$stubForBuild = $sfxStub
$iconPath     = "file_usage_finder_logo.ico"

if (Test-Path -Path $iconPath) {
    $toolsDir      = Join-Path $toolsRoot "rcedit"
    $rceditExePath = Join-Path $toolsDir "rcedit-x64.exe"
    $rcedit        = $null

    if (-not (Test-Path -Path $rceditExePath)) {
        Write-Host "Downloading rcedit (for setting Windows EXE icon on SFX stub)..." -ForegroundColor Yellow
        if (-not (Test-Path -Path $toolsDir)) {
            New-Item -ItemType Directory -Path $toolsDir -Force | Out-Null
        }

        $rceditUrl = "https://github.com/electron/rcedit/releases/latest/download/rcedit-x64.exe"
        try {
            Invoke-WebRequest -Uri $rceditUrl -OutFile $rceditExePath -UseBasicParsing
        } catch {
            Write-Host "Warning: Failed to download rcedit from ${rceditUrl}: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    if (Test-Path -Path $rceditExePath) {
        $rcedit = $rceditExePath
    } else {
        $rceditCmd = Get-Command rcedit.exe -ErrorAction SilentlyContinue
        if (-not $rceditCmd) {
            $rceditCmd = Get-Command rcedit-x64.exe -ErrorAction SilentlyContinue
        }
        if ($rceditCmd) {
            $rcedit = $rceditCmd.Path
        }
    }

    if ($rcedit) {
        try {
            $customStub = Join-Path $toolsRoot "7zSD_custom.sfx"
            Copy-Item -Path $sfxStub -Destination $customStub -Force

            Write-Host "Applying custom icon to SFX stub with rcedit..." -ForegroundColor Yellow
            & $rcedit $customStub --set-icon $iconPath
            $rceditExitCode = $LASTEXITCODE

            if ($rceditExitCode -eq 0) {
                Write-Host "Applied custom icon to SFX stub: $customStub" -ForegroundColor Green
                $stubForBuild = $customStub
            } else {
                Write-Host "Warning: rcedit failed when applying icon to SFX stub (exit code $rceditExitCode); using default stub icon." -ForegroundColor Yellow
            }
        } catch {
            Write-Host "Warning: Exception while applying icon to SFX stub via rcedit: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    } else {
        Write-Host "Note: rcedit is not available; using default SFX stub icon." -ForegroundColor Yellow
    }
} else {
    Write-Host "Note: Icon file '$iconPath' not found; using default SFX stub icon." -ForegroundColor Yellow
}

# Assemble the final portable EXE: 7z.sfx + payload.7z + config
if (Test-Path -Path $portableExe) {
    Remove-Item -Path $portableExe -Force
}

# Use cmd.exe copy /b to concatenate binaries reliably.
# For installer SFX modules the correct order is:
#   SFX stub + config.txt + archive.7z
$cmd = "copy /b `"$stubForBuild`" + `"$configFile`" + `"$payload7z`" `"$portableExe`" /Y"
cmd /c $cmd | Out-Null

if (-not (Test-Path -Path $portableExe)) {
    Write-Host "✗ Failed to create portable EXE" -ForegroundColor Red
    exit 1
}

# Clean up intermediate files
Remove-Item -Path $payload7z,$configFile -Force -ErrorAction SilentlyContinue

# Icon handling note:
#
# We apply the custom icon to a *copy* of the SFX stub before building the
# self-extracting archive. We deliberately avoid touching the final EXE after
# the 7z archive has been appended, because many PE-editing tools (including
# rcedit) will drop the overlay data — which would destroy the embedded 7z
# archive and cause "File is corrupt" / "Not a 7z archive" errors.

Write-Host "" 
Write-Host "✓ Build complete!" -ForegroundColor Green
Write-Host "Self-contained EXE: $portableExe" -ForegroundColor Cyan
Write-Host "(This single file can be copied to any Windows machine and run; it will self-extract and start FileUsageFinder.)" -ForegroundColor Cyan
