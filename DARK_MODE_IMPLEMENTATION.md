# Dark Mode Implementation

## Overview
Dark mode has been successfully implemented with a toggle button and persistent theme preference.

## What Was Added

### 1. Theme Provider (`lib/providers/theme_provider.dart`)
- Manages theme state using Flutter's `ChangeNotifier`
- Persists user preference using `shared_preferences`
- Supports three modes: light, dark, and system (follows OS preference)
- Methods:
  - `toggleTheme()`: Switches between light and dark mode
  - `setThemeMode(ThemeMode)`: Sets a specific theme mode
  - `_loadTheme()`: Loads saved theme preference on app start

### 2. Updated Main App (`lib/main.dart`)
- Modified `MyApp` to be a `StatefulWidget` to manage theme state
- Added `ListenableBuilder` to rebuild UI when theme changes
- Configured both light and dark themes with Material 3 design
- Added theme provider parameter to `FileUsageFinderPage`

### 3. Dark Mode Toggle Button
- Added to AppBar in the top-right corner
- Three modes that cycle on click:
  - **System Mode** (🔆 brightness_auto): Follows OS preference, defaults to light if can't determine
  - **Light Mode** (☀️ light_mode): Always light theme
  - **Dark Mode** (🌙 dark_mode): Always dark theme
- Includes descriptive tooltips showing current mode
- Persists preference across app restarts

### 4. Theme-Aware UI Elements
- **Main App**: Drag overlay uses theme-aware surface color
- **File Browser**: Fully dark mode compatible
  - Container background adapts to theme
  - Top bar with proper dark background (grey[850])
  - Path text field with dark background (grey[900])
  - List item selection colors (blue[900] for focused, grey[800] for unfocused)
  - File/folder icon colors adjust for visibility
  - Bottom bar border and text colors adapt
- All Material widgets automatically adapt to the selected theme

## Dependencies Added
- `shared_preferences: ^2.3.3` - For persistent theme storage

## How to Use
1. Click the theme icon in the top-right corner of the AppBar
2. The theme will cycle: System → Light → Dark → System
   - **System**: Follows your OS theme preference (defaults to light if undetermined)
   - **Light**: Always uses light theme
   - **Dark**: Always uses dark theme
3. Your preference is automatically saved and will persist across app restarts
4. The file browser dialog will also respect the selected theme

## Technical Details

### Theme Storage
- Key: `'theme_mode'`
- Value: String representation of `ThemeMode` enum (ThemeMode.system, ThemeMode.light, or ThemeMode.dark)
- Storage: Device local storage via SharedPreferences
- Default: ThemeMode.system (falls back to light if system preference can't be determined)

### Theme Colors
- **Light Theme**: Blue seed color with light brightness
- **Dark Theme**: Blue seed color with dark brightness
- Both use Material 3 design system with automatic color scheme generation

### Future Enhancements (Optional)
- Add theme selection in settings dialog (in addition to quick toggle)
- Customize color schemes for light and dark modes separately
- Add theme animation transitions
- Add more granular theme customization options
