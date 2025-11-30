import 'package:file_usage_finder/services/file_handle_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ProcessInfo formatting', () {
    test('formattedMemory returns N/A when workingSetSize is null', () {
      final info = ProcessInfo(pid: 1, processName: 'test');
      expect(info.formattedMemory, 'N/A');
    });

    test('formattedMemory formats bytes as MB with one decimal', () {
      final info = ProcessInfo(
        pid: 1,
        processName: 'test',
        workingSetSize: 15728640, // 15 MB
      );
      expect(info.formattedMemory, '15.0 MB');
    });

    test('formattedStartTime parses /Date(…)/ JSON date', () {
      final date = DateTime(2025, 1, 2, 3, 4, 5);
      final millis = date.millisecondsSinceEpoch;
      final info = ProcessInfo(
        pid: 1,
        processName: 'test',
        startTime: '/Date($millis)/',
      );

      final formatted = info.formattedStartTime;
      // Expect yyyy-MM-dd HH:mm:ss
      expect(formatted, contains('2025-01-02'));
      expect(formatted, contains('03:04:05'));
    });

    test('formattedStartTime falls back to raw value on parse error', () {
      final info = ProcessInfo(
        pid: 1,
        processName: 'test',
        startTime: '/Date(invalid)/',
      );
      expect(info.formattedStartTime, '/Date(invalid)/');
    });

    test('privilegeLevel maps bool to human-readable string', () {
      expect(
        ProcessInfo(pid: 1, processName: 'p', isElevated: true).privilegeLevel,
        'Administrator',
      );
      expect(
        ProcessInfo(pid: 1, processName: 'p', isElevated: false).privilegeLevel,
        'Standard User',
      );
      expect(
        ProcessInfo(pid: 1, processName: 'p').privilegeLevel,
        'Unknown',
      );
    });

    test('formattedCpu returns percentage string when cpuUsage present', () {
      final info = ProcessInfo(pid: 1, processName: 'p', cpuUsage: 12.345);
      expect(info.formattedCpu, '12.3%');
    });

    test('formattedCpu returns N/A when cpuUsage is null', () {
      final info = ProcessInfo(pid: 1, processName: 'p');
      expect(info.formattedCpu, 'N/A');
    });
  });
}
