# File Usage Finder

A Windows desktop application built with Flutter that helps identify which processes are using a specific file. Designed for tech support teams to quickly diagnose file access issues.

## Features

- 📁 **File Selection**: Browse and select any file on your system
- 🔍 **Process Detection**: Scan for all processes that have handles to the selected file
- 📊 **Process Details**: View process description, name, PID, company, version, and executable path
- ⚠️ **Process Termination**: Safely terminate processes that are locking files (with confirmation)
- 💾 **Export Results**: Save scan results to timestamped text files for documentation
- 🖥️ **Native Windows**: Uses SysInternals Handle utility for robust file handle detection
- 🌓 **Dark Mode**: Toggle between system, light, and dark themes with persistent preference
- 🎒 **Portable Settings**: Settings stored in JSON file next to executable for easy deployment

## Requirements

- Windows 7 or later (compatible with most Windows versions)
- No additional runtime dependencies - all bundled in the executable (Handle.exe is automatically downloaded if needed)

## Building from Source

### Prerequisites

- Flutter SDK (3.10.1 or later)
- Visual Studio 2019 or later with C++ build tools
- Windows 10 SDK

### Build Steps

1. Clone the repository:
```bash
git clone <repository-url>
cd file_usage_finder
```

2. Get Flutter dependencies:
```bash
flutter pub get
```

3. Build the release executable:
```bash
flutter build windows --release
```

4. Apply administrator manifest for optimal performance:
```powershell
.\apply_admin_manifest.ps1
```

The executable will be located at:
```
build\windows\x64\runner\Release\file_usage_finder.exe
```

**Note:** The `apply_admin_manifest.ps1` script configures the executable to always request administrator privileges, which is required for `Handle.exe` to enumerate handles from all processes.

## Usage

1. Launch `file_usage_finder.exe`
2. Toggle theme mode using the icon in the top-right corner (optional)
   - Cycles through: System → Light → Dark → System
   - Default is System mode (follows your OS preference)
3. Click "Select File" (or drag & drop) to choose a target file
4. Click "Scan" to find all processes using that file
5. View the list of processes
6. Optionally, click the red X button to terminate a process (requires administrator privileges for system processes)

## Technical Details

### Architecture

- **UI Framework**: Flutter (Material Design 3)
- **Process Detection**:
  - **Method**: SysInternals `Handle.exe` utility - downloads automatically to temp folder if missing. This provides the most reliable detection of open file handles.
  - **Process Details**: PowerShell `Get-Process` to enrich PID with Description, Company, Product, and Version info.
- **Process Termination**: Windows `taskkill` command with confirmation dialogs

### Limitations

- Requires internet connection on first run to download `Handle.exe` (unless pre-deployed)
- Requires administrator privileges to see handles from system processes
- Requires elevated privileges to terminate system processes

## Project Structure

```
file_usage_finder/
├── lib/
│   ├── main.dart                          # Main UI
│   ├── providers/
│   │   └── theme_provider.dart            # Theme management
│   └── services/
│       └── file_handle_service.dart       # Windows API integration
├── windows/                               # Windows platform code
├── pubspec.yaml                          # Dependencies
└── README.md                             # This file
```

## Dependencies

- `flutter`: Flutter framework
- `path`: File path manipulation

## License

[Add your license here]

## Support

For issues or questions, please contact your tech support team.
