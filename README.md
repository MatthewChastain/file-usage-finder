# File Usage Finder

A small Windows desktop utility (built with Flutter) that tells you **which processes are using a specific file** and gives you enough context to fix the problem quickly.

It is aimed at help-desk / tech-support workflows where you need to answer questions like:

- "What is locking this PST / database / log file?"
- "Which exact Excel/Word instance has this file open?"
- "Which process do I need to terminate so the installer can continue?"

---

## Key Features

### File & Process Discovery
- 📁 **Target file selection**
  - Type or paste a full path
  - Use the built-in **keyboard-friendly file browser dialog**
  - Quick access to the last 10 scanned files via a **Recent Files** menu
- 🔍 **Process detection**
  - Uses the Sysinternals **Handle.exe** tool to enumerate processes with open handles to the selected file
  - De-duplicates by PID and enriches each process with rich metadata

### Rich Process Details
For each process that is using the file you get:

- Name and description (e.g. `EXCEL.EXE` / "Microsoft Excel")
- PID and memory usage
- **Approximate lock duration** (how long the process has been running)
- Executable path
- Company, product, file version
- User account (`DOMAIN\User`)
- Parent process and PID
- Thread count, handle count
- CPU usage
- **Full command line** used to start the process

All of this is shown in an expandable **process card** with a clean, dark‑mode aware layout.

### Power Tools for Tech Support
- ⚠️ **Process termination (with confirmation)**
  - Terminate a process directly from the UI
  - Confirmation dialog explains that force-closing may cause data loss
  - Uses `taskkill /F /PID <pid>` under the hood
- 📋 **Quick copy buttons**
  - Copy **PID**, **executable path**, or **command line** with one click
  - Top-level status line confirms clipboard operations
- 📤 **Export scan results**
  - Exports to a user‑chosen `.txt` file (via native save dialog)
  - Includes:
    - Scan timestamp
    - Target file path
    - Machine info (host name, OS, user, working dir, executable path)
    - Full process list with key metadata
- 🕒 **Background refresh of results**
  - After a manual scan, the app automatically re-scans every 5 seconds
  - Keeps results up to date while you watch for a lock to clear
  - Only runs while a file is selected and at least one process is found

### File Context
- ℹ️ **File information panel** (shown when a path exists on disk)
  - For files: name, size (KB/MB/GB), last modified timestamp, type/extension
  - For folders: name, modified time, item counts (files vs folders)
  - If the path does not exist, clearly shows *"Not Found"*
- 📂 **Open File Location**
  - Opens Windows Explorer focused on the selected file via `explorer /select, <path>`

### UX & Settings
- 🌓 **Light / Dark theme toggle**
  - App bar icon toggles between **light** and **dark** modes
  - Choice is persisted using `shared_preferences` (per‑user on the machine)
- 🕘 **Recent file history**
  - Clock icon in the "Target File" card shows a menu of the last 10 scanned files
  - Includes a **"Clear History"** action
  - Also persisted via `shared_preferences`

#### Theme behavior details

- Light theme: bright backgrounds, dark text, blue accents.
- Dark theme: dark grey backgrounds, light text, blue accents tuned for contrast.
- Most widgets (cards, text, dialogs, file browser rows) adapt automatically via Material 3.

#### Settings portability

- By default, settings are **per-user** via the registry through `shared_preferences`.
- If you prefer fully portable settings (e.g., on USB/network share) you can:
  - Replace `PortableThemeProvider` with a file-based implementation that writes a `settings.json` next to the executable.
  - Include that JSON in your deployment folder and copy it with the EXE to preserve defaults.
- This repository’s default configuration favors ease-of-use and per-user isolation rather than strict portability.

---

## How It Works (Under the Hood)

### Handle.exe integration

The app relies on the official **Sysinternals Handle** tool to discover which processes have a particular file open.

1. On first use, `Handle.exe` is downloaded to the OS temp directory using PowerShell:
   - URL: `https://live.sysinternals.com/handle.exe`
   - Location: `%TEMP%\Handle.exe`
2. For each scan, the app runs:
   - `Handle.exe -nobanner -accepteula <full-path-to-file>`
3. The textual output is parsed to identify PIDs and process names.
4. For each PID, the app runs a PowerShell script that uses `Get-Process` and WMI to populate:
   - Description, company, product, file version
   - Working set, CPU, start time
   - Main window title
   - Command line (`Win32_Process.CommandLine`)
   - User name and domain
   - Parent process info, thread count, handle count

If Handle.exe cannot be downloaded, scanning fails gracefully and the app continues running (you’ll just see no processes / errors in the status line).

### Process termination

When you choose to terminate a process, the app runs:

```text
taskkill /F /PID <pid>
```

The result is checked and you get a success/failure message in the status line. System processes and processes owned by other users may require elevation and can fail; that is expected behavior.

### Settings persistence

Settings are stored using `shared_preferences`, which on Windows is backed by the per‑user registry hive.

Persisted values include:

- Current theme mode (light or dark)
- List of up to 10 recent file paths

No JSON configuration file is required in the app directory; everything is per‑user and local to the machine.


---

## Requirements

- **Target systems** (where you run the app):
  - Windows 10 or later is recommended.
  - No Flutter or 7-Zip installation required.
  - **Internet access (first run only)** to download `Handle.exe`, unless you pre-stage it in `%TEMP%`.
- **Build machine** (where you build the EXE):
  - Windows with the tools below installed and on your `PATH`:
    - Flutter SDK with Windows desktop enabled.
    - Visual Studio with C++ Desktop workload and Windows 10 SDK.
    - [7-Zip](https://www.7-zip.org/) with `7z.exe` and `7z.sfx` available (for single-file EXE packaging).
- **Permissions at runtime**:
  - Normal user rights are enough to see processes you own.
  - Administrator rights are required to:
    - See handles owned by some system processes.
    - Terminate protected processes.

---

## Building from Source

### Prerequisites

- [Flutter](https://flutter.dev/) SDK **3.10.1+** with Windows desktop enabled
- Visual Studio 2019 or later with **C++ Desktop Development** workload
- Windows 10 SDK

### Steps

1. **Clone the repository**

```bash
git clone <your-fork-or-clone-url>
cd file-usage-finder
```

2. **Install dependencies**

```bash
flutter pub get
```

3. **Run locally (debug)**

```bash
flutter run -d windows
```

4. **Build a single-file EXE for distribution**

On your build machine (with 7-Zip installed):

```powershell
# Optional: clean build
./build.ps1 -Clean

# Normal build + package
./build.ps1
```

This will:

- Run `flutter build windows`.
- Copy the build output into the `output/` folder.
- Create a self-extracting EXE at:

```text
output\\FileUsageFinder.exe
```

You can copy **just this file** to any Windows 10+ machine and run it; it will self-extract and start File Usage Finder.

5. **(Optional) Apply administrator manifest to the runner EXE**

If you want the underlying runner EXE (in `build/windows/x64/runner/Release`) to always request elevation, you can use the helper script:

```powershell
./apply_admin_manifest.ps1
```

This rewrites the manifest of the built runner EXE so Windows prompts for admin on launch the next time you build/package.

---

## Usage Walkthrough

1. **Start the app**
   - If you built the portable EXE: run `output\\FileUsageFinder.exe` on any Windows 10+ machine.
   - If you’re running from the build tree: run `build\\\\windows\\\\x64\\\\runner\\\\Release\\\\file_usage_finder.exe`.

2. **Select a target file**
   - Type or paste a path into the text box, **or**
   - Click **Browse Files** to open the custom file browser
   - Use the history icon to pick from recent files, if available

3. **Inspect file details**
   - Once a valid path is selected, the **File Information** card appears
   - Confirm you’re looking at the correct file (size, modified time, etc.)

4. **Scan for processes**
   - Click **Scan**
   - If `Handle.exe` is missing, it will be downloaded automatically
   - Matching processes appear in the **Processes Using This File** list

5. **Drill into a process**
   - Expand a process card to see detailed information:
     - Who is running it, from where, since when, with what command line
   - Use **Copy PID**, **Copy Path**, **Copy Command** to get data into tickets/scripts

6. **Watch for changes**
   - After a successful scan, the app will automatically re‑scan every 5 seconds
   - When all processes release the file, the list will clear without you having to press **Scan** again

7. **Terminate a process (optional)**
   - Click the red **X** on a process card
   - Confirm in the dialog
   - The list refreshes afterward so you can see remaining locks

8. **Export results**
   - Click **Export** to save a text report
   - Choose the location and filename from the standard Windows save dialog

---

## Project Structure

```text
file-usage-finder/
├── lib/
│   ├── main.dart                         # App entry point & main UI
│   ├── providers/
│   │   └── portable_theme_provider.dart  # Theme + recent-files persistence
│   ├── services/
│   │   └── file_handle_service.dart      # Handle.exe + PowerShell integration
│   └── widgets/
│       ├── file_browser.dart             # Keyboard-friendly file browser dialog
│       ├── file_info_panel.dart          # File/folder metadata display
│       └── process_card.dart             # Expandable process details cards
├── windows/                              # Generated Windows runner + platform glue
├── test/
│   └── widget_test.dart                  # Basic smoke test for main UI
├── build.ps1                             # Helper script for Windows builds (build + package)
├── LICENSE                               # MIT license
└── README.md                             # This file
```

---

## Testing

Run the Flutter test suite:

```bash
flutter test
```

Included tests today:

- **Widget smoke test** (`test/widget_test.dart`)
  - Verifies the main UI loads and shows the app title, target file label, and Scan button.
- **`ProcessInfo` formatting tests** (`test/process_info_test.dart`)
  - Validate that memory, CPU usage, privilege level, and JSON-style start times are formatted as expected.
- **`PortableThemeProvider` behavior tests** (`test/portable_theme_provider_test.dart`)
  - Confirm theme mode defaults and toggling.
  - Ensure recent file history is capped at 10 entries, deduplicated, and can be cleared.

For future expansion, you may want to add:

- Unit tests that exercise parsing of `Handle.exe` output using captured sample output.
- Golden tests for the main UI under light and dark themes.
- End-to-end tests that simulate a full support workflow (select file → scan → export).

---

## Contributing & License

This project is intended to be used and extended as an open-source utility.

> Note: File Usage Finder is MIT-licensed, but it relies on Microsoft Sysinternals Handle.exe at runtime, which is licensed separately under Microsoft’s terms and is not distributed as part of this repository.

- Please open issues or pull requests with fixes and enhancements.
- Before sending a PR, ensure `flutter analyze` and `flutter test` both pass.

> **License:** MIT. See the `LICENSE` file at the repo root for full terms.
