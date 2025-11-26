#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Locks a file to prevent other processes from accessing it.

.DESCRIPTION
    Opens a file with exclusive access and keeps it locked until the user presses Enter.
    This is useful for testing file locking scenarios.

.PARAMETER FilePath
    The path to the file to lock. If the file doesn't exist, it will be created.

.PARAMETER LockMode
    The type of lock to apply:
    - ReadWrite: Prevents both reading and writing (default)
    - Read: Prevents reading but allows writing
    - Write: Prevents writing but allows reading

.EXAMPLE
    .\lock_file.ps1 -FilePath "C:\temp\test.txt"
    
.EXAMPLE
    .\lock_file.ps1 -FilePath "test.txt" -LockMode Write
#>

param(
    [Parameter(Mandatory=$true, HelpMessage="Path to the file to lock")]
    [string]$FilePath,
    
    [Parameter(Mandatory=$false)]
    [ValidateSet("ReadWrite", "Read", "Write")]
    [string]$LockMode = "ReadWrite"
)

# Resolve to absolute path
$FilePath = Resolve-Path -Path $FilePath -ErrorAction SilentlyContinue
if (-not $FilePath) {
    $FilePath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($PSBoundParameters['FilePath'])
}

# Create the file if it doesn't exist
if (-not (Test-Path -Path $FilePath)) {
    Write-Host "File does not exist. Creating: $FilePath" -ForegroundColor Yellow
    New-Item -Path $FilePath -ItemType File -Force | Out-Null
}

Write-Host "File Locker" -ForegroundColor Cyan
Write-Host "==========" -ForegroundColor Cyan
Write-Host "File: $FilePath" -ForegroundColor White
Write-Host "Lock Mode: $LockMode" -ForegroundColor White
Write-Host ""

# Determine file access and share modes
$fileAccess = switch ($LockMode) {
    "ReadWrite" { [System.IO.FileAccess]::ReadWrite }
    "Read"      { [System.IO.FileAccess]::Read }
    "Write"     { [System.IO.FileAccess]::Write }
}

# FileShare.None means no other process can access the file
$fileShare = [System.IO.FileShare]::None

try {
    # Open the file with exclusive access
    $fileStream = [System.IO.File]::Open(
        $FilePath,
        [System.IO.FileMode]::Open,
        $fileAccess,
        $fileShare
    )
    
    Write-Host "✓ File is now LOCKED" -ForegroundColor Green
    Write-Host ""
    Write-Host "The file is currently locked with $LockMode access." -ForegroundColor Yellow
    Write-Host "Other processes will not be able to access this file." -ForegroundColor Yellow
    Write-Host ""
    Write-Host "Press Enter to unlock and exit..." -ForegroundColor Cyan
    
    # Keep the lock until user presses Enter
    $null = Read-Host
    
    Write-Host "✓ Releasing lock..." -ForegroundColor Green
}
catch {
    Write-Host "✗ Error locking file: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
finally {
    # Always close the file stream
    if ($fileStream) {
        $fileStream.Close()
        $fileStream.Dispose()
    }
}

Write-Host "✓ File unlocked successfully" -ForegroundColor Green
