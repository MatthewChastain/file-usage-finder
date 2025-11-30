import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Theme and recent-files provider that stores settings using
/// shared_preferences. On Windows this uses the registry under
/// the hood (per-user settings).
class PortableThemeProvider extends ChangeNotifier {
  static const String _themeKey = 'theme_mode';
  static const String _recentFilesKey = 'recent_files';
  static const int _maxRecentFiles = 10;
  
  // Default to light mode; user can toggle between light and dark.
  ThemeMode _themeMode = ThemeMode.light;
  List<String> _recentFiles = [];
  
  ThemeMode get themeMode => _themeMode;
  List<String> get recentFiles => List.unmodifiable(_recentFiles);
  
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  
  PortableThemeProvider() {
    _loadFromPrefs();
  }
  
  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final themeModeString = prefs.getString(_themeKey);
      if (themeModeString != null) {
        _themeMode = ThemeMode.values.firstWhere(
          (mode) => mode.toString() == themeModeString,
          orElse: () => ThemeMode.light,
        );
      }
      final recent = prefs.getStringList(_recentFilesKey);
      if (recent != null) {
        _recentFiles = recent.take(_maxRecentFiles).toList();
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading theme settings: $e');
    }
  }
  
  Future<void> _saveToPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeKey, _themeMode.toString());
      await prefs.setStringList(_recentFilesKey, _recentFiles);
    } catch (e) {
      debugPrint('Error saving theme settings: $e');
    }
  }
  
  Future<void> toggleTheme() async {
    // Toggle between light and dark only.
    _themeMode = _themeMode == ThemeMode.dark
        ? ThemeMode.light
        : ThemeMode.dark;

    await _saveToPrefs();
    notifyListeners();
  }
  
  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await _saveToPrefs();
    notifyListeners();
  }
  
    Future<void> addRecentFile(String filePath) async {
    // Remove if already exists
    _recentFiles.remove(filePath);
    // Add to beginning
    _recentFiles.insert(0, filePath);
    // Limit to max
    if (_recentFiles.length > _maxRecentFiles) {
      _recentFiles = _recentFiles.sublist(0, _maxRecentFiles);
    }
    await _saveToPrefs();
    notifyListeners();
  }
  
  Future<void> clearRecentFiles() async {
    _recentFiles.clear();
    await _saveToPrefs();
    notifyListeners();
  }
}
