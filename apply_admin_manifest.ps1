# Apply administrator manifest to the built executable
# This script must be run after 'flutter build windows --release'

$ErrorActionPreference = "Stop"

# Paths
$exePath = "build\windows\x64\runner\Release\file_usage_finder.exe"
$manifestPath = "windows\runner\admin.manifest"

# Find mt.exe in Windows SDK
$mtExe = Get-ChildItem -Path "C:\Program Files (x86)\Windows Kits\" -Recurse -Filter "mt.exe" -ErrorAction SilentlyContinue | 
         Where-Object { $_.FullName -match "\\bin\\.*\\x64\\mt.exe" } | 
         Select-Object -First 1

if (-not $mtExe) {
    Write-Error "Could not find mt.exe in Windows SDK. Please ensure Windows SDK is installed."
    exit 1
}

Write-Host "Found mt.exe at: $($mtExe.FullName)"

# Check if files exist
if (-not (Test-Path $exePath)) {
    Write-Error "Executable not found at: $exePath. Please build the app first with 'flutter build windows --release'"
    exit 1
}

if (-not (Test-Path $manifestPath)) {
    Write-Error "Manifest file not found at: $manifestPath"
    exit 1
}

# Apply manifest
Write-Host "Applying administrator manifest to executable..."
& $mtExe.FullName -manifest $manifestPath -outputresource:"$exePath;#1"

if ($LASTEXITCODE -eq 0) {
    Write-Host "✓ Successfully applied administrator manifest!" -ForegroundColor Green
    Write-Host "The executable will now request administrator privileges when launched."
} else {
    Write-Error "Failed to apply manifest. Exit code: $LASTEXITCODE"
    exit 1
}
