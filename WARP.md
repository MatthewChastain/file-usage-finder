# WARP.md

This file provides guidance to WARP (warp.dev) when working with code in this repository.

## Project Overview

File Usage Finder is a Windows desktop application built with Flutter that identifies which processes are using a specific file. This is a tech support tool designed for diagnosing file access issues on Windows systems.

**Key Technologies:**
- Flutter (Material Design 3)
- Dart 3.10.1+
- PowerShell integration for Windows API calls
- Native file system operations via FFI

## Development Commands

### Setup
```bash
# Install dependencies
flutter pub get
```

### Building
```bash
# Automated build (RECOMMENDED - use this after any code changes)
.\build.ps1
# This script:
# - Builds the release executable
# - Applies the admin manifest
# - Copies artifacts to the output folder
# - Shows build statistics

# Manual build steps (if needed)
flutter build windows --release
.\apply_admin_manifest.ps1  # Configures admin privileges

# Build debug executable (development)
flutter build windows --debug

# The release executable will be at:
# build\windows\x64\runner\Release\file_usage_finder.exe
# After running build.ps1: output\file_usage_finder.exe
```

**Important:** Always run `build.ps1` after making code changes. This ensures the output folder has the latest version with proper configuration.

**Note:** The `apply_admin_manifest.ps1` script configures the executable to always request administrator privileges on launch, which enables `Handle.exe` to see handles from all processes.

### Running
```bash
# Run in debug mode (hot reload enabled)
flutter run -d windows

# Run in release mode
flutter run -d windows --release
```

### Testing
```bash
# Run all tests
flutter test

# Run tests with coverage
flutter test --coverage

# Run specific test file
flutter test test/widget_test.dart
```

### Code Quality
```bash
# Run static analysis
flutter analyze

# Check for formatting issues
dart format --set-exit-if-changed .

# Auto-format all Dart files
dart format .
```

### Cleaning
```bash
# Clean build artifacts and get fresh dependencies
flutter clean
flutter pub get
```

## Architecture

### Core Structure

The application follows a simple layered architecture:

```
lib/
├── main.dart                          # UI layer - Material Design 3 UI
└── services/
    └── file_handle_service.dart       # Business logic - PowerShell/Windows API integration
```

### Key Components

**1. UI Layer (`main.dart`)**
- `MyApp`: Root MaterialApp with Material 3 theme
- `FileUsageFinderPage`: Main stateful widget
- `_FileUsageFinderPageState`: Manages UI state and user interactions

**2. Service Layer (`services/file_handle_service.dart`)**
- `FileHandleService`: Core business logic for process detection
- `ProcessInfo`: Data model representing a process with file handles

### Process Detection Strategy

The application uses a **SysInternals Handle utility approach** via PowerShell:

**Process Detection**
- Downloads `Handle.exe` from SysInternals if not present
- Runs `Handle.exe -nobanner -accepteula <path>`
- Parses output to extract PIDs
- Enriches PID with details using `Get-Process` (Description, Company, Product, Version)

**PowerShell Integration Pattern**

All Windows API interactions are performed through `Process.run()` calls to PowerShell:

```dart
final result = await Process.run(
  'powershell',
  ['-NoProfile', '-Command', '<script>'],
);
```

Key features:
- PowerShell scripts return JSON for structured data
- Handles both single object and array JSON responses
- Graceful error handling with fallback strategies

### State Management

Uses Flutter's built-in `StatefulWidget` pattern:
- `_selectedFilePath`: Currently selected file path
- `_processes`: List of detected processes
- `_isScanning`: Loading state for async operations

### Process Termination

Uses Windows `taskkill` command:
```dart
Process.run('taskkill', ['/F', '/PID', pid.toString()])
```

Requires:
- User confirmation dialog before termination
- Administrator privileges for system processes
- UI refresh after successful termination

## Important Constraints

### Windows-Specific Behavior
- This app ONLY works on Windows - relies on `Handle.exe` and PowerShell
- The application requires Windows 7 or later
- Administrator privileges highly recommended for full visibility

### Detection Limitations
- Requires `Handle.exe` (auto-downloaded)
- Kernel-mode file locks may not be detected
- Some file handles might not be visible without admin rights

### Flutter/Dart Specific
- This is a **Windows-only** Flutter app (no Android/iOS/Web support)
- The `win32` and `ffi` packages provide Windows API access but are not used directly in current implementation
- PowerShell is used instead of direct FFI calls for simplicity

## Common Development Scenarios

### Adding New Process Detection Methods
Extend `FileHandleService.findProcessesUsingFile()` with additional PowerShell commands or consider using the `win32` package directly for lower-level Windows API access.

### Improving UI
The UI uses Material 3 components. Modify `_FileUsageFinderPageState.build()` to change layouts. The theme is defined in `MyApp.build()`.

### Handling Different File Types
Currently treats all files equally. To add file-type-specific logic, extend `FileHandleService` with file extension checking.

### Adding Logging
The app uses `print()` statements for errors. Consider adding a proper logging framework if detailed diagnostics are needed.

## Testing Notes

- Default test file: `test/widget_test.dart` (basic widget test)
- No unit tests currently exist for `FileHandleService`
- To test PowerShell integration, run manual tests on Windows with various locked files
- Administrator privileges may be required for full testing of process termination

## Dependencies

**Core:**
- `flutter`: UI framework
- `path`: ^1.9.0
- `desktop_drop`: ^0.4.4
- `cross_file`: ^0.3.4 (Transitive)

**Dev:**
- `flutter_test`: Testing framework
- `flutter_lints`: ^6.0.0 (Recommended lints)

**Note:** `ffi` and `win32` were previously used but have been removed in favor of `Handle.exe` parsing.
