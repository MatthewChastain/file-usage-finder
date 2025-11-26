import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;

/// Portable theme provider that stores settings in a JSON file
/// next to the executable, making settings portable across PCs
class PortableThemeProvider extends ChangeNotifier {
  static const String _settingsFileName = 'settings.json';
  static const String _themeKey = 'theme_mode';
  static const String _recentFilesKey = 'recent_files';
  static const String _autoRefreshKey = 'auto_refresh_enabled';
  static const String _refreshIntervalKey = 'refresh_interval';
  static const int _maxRecentFiles = 10;
  
  ThemeMode _themeMode = ThemeMode.system;
  List<String> _recentFiles = [];
  bool _autoRefreshEnabled = false;
  int _refreshInterval = 5; // seconds
  
  ThemeMode get themeMode => _themeMode;
  List<String> get recentFiles => List.unmodifiable(_recentFiles);
  bool get autoRefreshEnabled => _autoRefreshEnabled;
  int get refreshInterval => _refreshInterval;
  
  bool get isDarkMode {
    if (_themeMode == ThemeMode.system) {
      return false;
    }
    return _themeMode == ThemeMode.dark;
  }
  
  PortableThemeProvider() {
    _loadTheme();
  }
  
  /// Get the path to the settings file (next to executable)
  String _getSettingsFilePath() {
    // Get the directory where the executable is located
    final exePath = Platform.resolvedExecutable;
    final exeDir = path.dirname(exePath);
    return path.join(exeDir, _settingsFileName);
  }
  
  Future<void> _loadTheme() async {
    try {
      final settingsPath = _getSettingsFilePath();
      final settingsFile = File(settingsPath);
      
      if (await settingsFile.exists()) {
        final contents = await settingsFile.readAsString();
        final settings = jsonDecode(contents) as Map<String, dynamic>;
        
        if (settings.containsKey(_themeKey)) {
          final themeModeString = settings[_themeKey] as String;
          _themeMode = ThemeMode.values.firstWhere(
            (mode) => mode.toString() == themeModeString,
            orElse: () => ThemeMode.system,
          );
        }
        
        if (settings.containsKey(_recentFilesKey)) {
          _recentFiles = (settings[_recentFilesKey] as List)
              .cast<String>()
              .take(_maxRecentFiles)
              .toList();
        }
        
        if (settings.containsKey(_autoRefreshKey)) {
          _autoRefreshEnabled = settings[_autoRefreshKey] as bool;
        }
        
        if (settings.containsKey(_refreshIntervalKey)) {
          _refreshInterval = settings[_refreshIntervalKey] as int;
        }
        
        notifyListeners();
      }
    } catch (e) {
      // If we can't load settings, just use defaults
      debugPrint('Error loading settings: $e');
    }
  }
  
  Future<void> _saveSettings() async {
    try {
      final settingsPath = _getSettingsFilePath();
      final settingsFile = File(settingsPath);
      
      // Load existing settings or create new
      Map<String, dynamic> settings = {};
      if (await settingsFile.exists()) {
        try {
          final contents = await settingsFile.readAsString();
          settings = jsonDecode(contents) as Map<String, dynamic>;
        } catch (e) {
          // If file is corrupted, start fresh
          settings = {};
        }
      }
      
      // Update all settings
      settings[_themeKey] = _themeMode.toString();
      settings[_recentFilesKey] = _recentFiles;
      settings[_autoRefreshKey] = _autoRefreshEnabled;
      settings[_refreshIntervalKey] = _refreshInterval;
      
      // Write to file
      await settingsFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(settings),
      );
    } catch (e) {
      debugPrint('Error saving settings: $e');
    }
  }
  
  Future<void> toggleTheme() async {
    // Cycle: system -> light -> dark -> system
    switch (_themeMode) {
      case ThemeMode.system:
        _themeMode = ThemeMode.light;
        break;
      case ThemeMode.light:
        _themeMode = ThemeMode.dark;
        break;
      case ThemeMode.dark:
        _themeMode = ThemeMode.system;
        break;
    }
    
    await _saveSettings();
    notifyListeners();
  }
  
  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await _saveSettings();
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
    await _saveSettings();
    notifyListeners();
  }
  
  Future<void> clearRecentFiles() async {
    _recentFiles.clear();
    await _saveSettings();
    notifyListeners();
  }
  
  Future<void> setAutoRefreshEnabled(bool enabled) async {
    _autoRefreshEnabled = enabled;
    await _saveSettings();
    notifyListeners();
  }
  
  Future<void> setRefreshInterval(int seconds) async {
    _refreshInterval = seconds;
    await _saveSettings();
    notifyListeners();
  }
}
