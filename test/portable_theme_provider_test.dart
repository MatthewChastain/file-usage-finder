import 'package:file_usage_finder/providers/portable_theme_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PortableThemeProvider', () {
    test('defaults to light mode and can toggle to dark', () async {
      SharedPreferences.setMockInitialValues({});

      final provider = PortableThemeProvider();

      // Give the async _loadFromPrefs() a moment to complete.
      await Future.delayed(const Duration(milliseconds: 10));

      expect(provider.themeMode, ThemeMode.light);

      await provider.toggleTheme();

      expect(provider.themeMode, ThemeMode.dark);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_mode'), ThemeMode.dark.toString());
    });

    test('recent files list is capped and deduplicated', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = PortableThemeProvider();
      await Future.delayed(const Duration(milliseconds: 10));

      // Add 12 files, some duplicates
      for (var i = 0; i < 12; i++) {
        await provider.addRecentFile('C:/file_$i.txt');
      }
      // Add duplicate of last
      await provider.addRecentFile('C:/file_11.txt');

      expect(provider.recentFiles.length, lessThanOrEqualTo(10));
      // Most recent should be last added
      expect(provider.recentFiles.first, 'C:/file_11.txt');
      // Oldest entries should have been dropped
      expect(provider.recentFiles.contains('C:/file_0.txt'), isFalse);
    });

    test('clearRecentFiles empties history', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = PortableThemeProvider();
      await Future.delayed(const Duration(milliseconds: 10));

      await provider.addRecentFile('C:/foo.txt');
      expect(provider.recentFiles, isNotEmpty);

      await provider.clearRecentFiles();
      expect(provider.recentFiles, isEmpty);
    });
  });
}
