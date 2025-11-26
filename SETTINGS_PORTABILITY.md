# Settings Portability Guide

## Current Behavior (Registry-Based)

### Where Settings Are Stored
The application currently uses `shared_preferences` which stores settings in the **Windows Registry**:
- Location: `HKEY_CURRENT_USER\Software\flutter\{app_name}`
- Settings stored: Theme mode preference (System/Light/Dark)

### What This Means
- ❌ Settings do NOT travel with the executable
- ❌ Moving the `.exe` to another PC starts with default settings
- ✅ Each Windows user on the same PC has their own settings
- ✅ Settings persist even if you delete and re-download the `.exe`

### Use Cases
**Best for:**
- Installed applications on a single PC
- Multi-user environments where each user wants their own preferences
- Corporate deployments where settings should be user-specific

## Portable Version (File-Based)

### Where Settings Are Stored
The portable version saves settings to `settings.json` in the **same directory as the executable**:
```
C:\path\to\app\
├── file_usage_finder.exe
├── settings.json          ← Settings stored here
└── output\                ← Export results
```

### What This Means
- ✅ Settings travel with the executable
- ✅ Copy the folder to USB/network drive and settings persist
- ✅ Easy to backup (just copy the folder)
- ✅ Easy to reset (just delete `settings.json`)
- ❌ All users on a PC share the same settings
- ❌ If you run from multiple locations, each has its own settings

### Use Cases
**Best for:**
- Tech support tools that move between PCs
- USB stick deployments
- Network share deployments
- Testing/troubleshooting where you want consistent settings

## Switching to Portable Mode

### Step 1: Update Dependencies
The portable version uses only built-in Dart libraries, so no dependency changes needed.

### Step 2: Update main.dart
Replace the import and class:

**Change this:**
```dart
import 'providers/theme_provider.dart';

// In _MyAppState:
final ThemeProvider _themeProvider = ThemeProvider();
```

**To this:**
```dart
import 'providers/portable_theme_provider.dart';

// In _MyAppState:
final PortableThemeProvider _themeProvider = PortableThemeProvider();
```

### Step 3: Update pubspec.yaml (Optional)
Since you're no longer using `shared_preferences`, you can remove it:

```yaml
dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.8
  path: ^1.9.0
  # shared_preferences: ^2.3.3  ← Can remove this line
```

### Step 4: Rebuild
```powershell
flutter build windows --release
```

## Example settings.json File

After running the app and changing the theme, `settings.json` will look like:
```json
{
  "theme_mode": "ThemeMode.dark"
}
```

## Hybrid Approach (Best of Both Worlds)

For maximum flexibility, you could support both modes:

```dart
class AdaptiveThemeProvider extends ChangeNotifier {
  final bool usePortableMode;
  
  AdaptiveThemeProvider({this.usePortableMode = true}) {
    _loadTheme();
  }
  
  Future<void> _loadTheme() async {
    if (usePortableMode) {
      // Load from file
    } else {
      // Load from registry
    }
  }
}
```

Then make it configurable:
```dart
// For portable deployment
final _themeProvider = PortableThemeProvider();

// For installed deployment
final _themeProvider = ThemeProvider();
```

## Additional Benefits of Portable Mode

### 1. **Settings Backup**
```powershell
# Backup your settings
Copy-Item settings.json settings.backup.json

# Restore settings
Copy-Item settings.backup.json settings.json
```

### 2. **Team Deployment**
```powershell
# Share settings with team
Copy-Item settings.json \\network-share\tools\file_usage_finder\
```

### 3. **Multi-Environment Configs**
```
file_usage_finder\
├── file_usage_finder.exe
├── settings.production.json
├── settings.testing.json
└── settings.json              ← Active config
```

### 4. **Version Control**
You can commit default settings to git:
```json
{
  "theme_mode": "ThemeMode.system",
  "recent_files": [],
  "auto_refresh_interval": 5
}
```

## Recommendation for Tech Support Use

**Use Portable Mode** because:
1. ✅ Tool can be deployed to USB stick or network share
2. ✅ Settings stay consistent across different support PCs
3. ✅ Easy to distribute updated settings to team
4. ✅ Can pre-configure default settings in deployment package
5. ✅ Users can easily reset to defaults (delete `settings.json`)

## Migration Path

If users already have settings in registry and you switch to portable mode:

```dart
Future<void> _migrateFromRegistry() async {
  final settingsFile = File(_getSettingsFilePath());
  
  // Only migrate if no file exists yet
  if (!await settingsFile.exists()) {
    try {
      // Try to read from registry
      final prefs = await SharedPreferences.getInstance();
      final registryTheme = prefs.getString('theme_mode');
      
      if (registryTheme != null) {
        // Write to file
        await settingsFile.writeAsString(
          jsonEncode({'theme_mode': registryTheme}),
        );
        debugPrint('Settings migrated from registry to file');
      }
    } catch (e) {
      debugPrint('Migration failed: $e');
    }
  }
}
```

Add this call in the PortableThemeProvider constructor:
```dart
PortableThemeProvider() {
  _migrateFromRegistry();
  _loadTheme();
}
```
