# Test script to demonstrate portable settings functionality
# This script shows that settings travel with the executable

Write-Host "Portable Settings Test" -ForegroundColor Cyan
Write-Host "=====================`n" -ForegroundColor Cyan

$exePath = "build\windows\x64\runner\Release\file_usage_finder.exe"
$settingsPath = "build\windows\x64\runner\Release\settings.json"
$testDir = "build\portable_test"

# Check if exe exists
if (-not (Test-Path $exePath)) {
    Write-Host "Error: Executable not found. Please build the app first:" -ForegroundColor Red
    Write-Host "  flutter build windows --release`n" -ForegroundColor Yellow
    exit 1
}

Write-Host "Step 1: Creating test directory..." -ForegroundColor Green
New-Item -ItemType Directory -Path $testDir -Force | Out-Null

Write-Host "Step 2: Copying executable to test directory..." -ForegroundColor Green
Copy-Item -Path "build\windows\x64\runner\Release\*" -Destination $testDir -Recurse -Force

Write-Host "`nStep 3: Creating a sample settings.json file..." -ForegroundColor Green
$sampleSettings = @{
    theme_mode = "ThemeMode.dark"
} | ConvertTo-Json
Set-Content -Path "$testDir\settings.json" -Value $sampleSettings

Write-Host "`nSettings file created:" -ForegroundColor Yellow
Get-Content "$testDir\settings.json"

Write-Host "`n`nStep 4: Test complete!" -ForegroundColor Green
Write-Host "`nTo verify portable settings work:" -ForegroundColor Cyan
Write-Host "1. Run: " -NoNewline
Write-Host "$testDir\file_usage_finder.exe" -ForegroundColor Yellow
Write-Host "2. The app should open in DARK mode (as specified in settings.json)" -ForegroundColor White
Write-Host "3. Toggle the theme using the button in top-right" -ForegroundColor White
Write-Host "4. Close and reopen the app - your theme choice is saved!" -ForegroundColor White
Write-Host "`n5. Copy the entire '$testDir' folder to another PC" -ForegroundColor White
Write-Host "   Your settings will travel with it!`n" -ForegroundColor Green

Write-Host "Test directory: " -NoNewline
Write-Host (Resolve-Path $testDir) -ForegroundColor Yellow
