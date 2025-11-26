# Theme Mode Reference

## Available Theme Modes

### 1. System Mode (Default) 🔆
- **Icon**: `brightness_auto`
- **Behavior**: Follows your operating system's theme preference
- **Fallback**: Defaults to light mode if OS preference cannot be determined
- **Best For**: Users who want the app to match their OS theme

### 2. Light Mode ☀️
- **Icon**: `light_mode`
- **Behavior**: Always displays in light theme regardless of OS setting
- **Colors**: 
  - Background: White/Light grey
  - Text: Dark colors
  - Accents: Blue
- **Best For**: Users who prefer light themes or work in bright environments

### 3. Dark Mode 🌙
- **Icon**: `dark_mode`
- **Behavior**: Always displays in dark theme regardless of OS setting
- **Colors**:
  - Background: Dark grey/Black tones
  - Text: Light colors
  - Accents: Blue (adjusted for dark background)
- **Best For**: Users who prefer dark themes or work in low-light environments

## Cycling Through Modes

Click the theme icon in the AppBar to cycle through modes:
```
System → Light → Dark → System → ...
```

Each click advances to the next mode in the sequence.

## Components That Adapt

### Main Application
- App bar background
- Card backgrounds
- Text colors
- Drag overlay colors
- Button styles

### File Browser Dialog
- Dialog background
- Top bar (navigation controls area)
- Path text field background
- List item selection colors:
  - Focused: Blue[900] (dark) / Blue[100] (light)
  - Unfocused: Grey[800] (dark) / Grey[200] (light)
- File/folder icon colors
- Bottom bar border
- Item count text

## Persistence

Your theme preference is saved locally using `SharedPreferences` and will:
- Persist across app restarts
- Be loaded automatically when the app launches
- Override the default System mode if previously set

## Technical Notes

- The app uses Material 3 design system
- Color schemes are generated from a blue seed color
- Dark theme uses adjusted brightness while maintaining brand colors
- All Material widgets automatically adapt to the theme
