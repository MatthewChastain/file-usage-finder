import 'dart:io';
import 'dart:convert';

/// Represents a process that has a handle to a file
class ProcessInfo {
  final int pid;
  final String processName;
  final String? executablePath;
  final String? windowTitle;
  final int? workingSetSize; // Memory usage in bytes
  final String? startTime;
  final String? description;
  final String? company;
  final String? product;
  final String? fileVersion;
  final bool? isElevated; // Running as administrator
  final String? userName; // User account running the process
  final int? parentProcessId; // Parent process ID
  final String? parentProcessName; // Parent process name
  final int? threadCount; // Number of threads
  final int? handleCount; // Number of handles
  final double? cpuUsage; // CPU usage percentage
  final String? commandLine; // Full command line used to start the process

  ProcessInfo({
    required this.pid,
    required this.processName,
    this.executablePath,
    this.windowTitle,
    this.workingSetSize,
    this.startTime,
    this.description,
    this.company,
    this.product,
    this.fileVersion,
    this.isElevated,
    this.userName,
    this.parentProcessId,
    this.parentProcessName,
    this.threadCount,
    this.handleCount,
    this.cpuUsage,
    this.commandLine,
  });

  String get formattedMemory {
    if (workingSetSize == null) return 'N/A';
    final mb = workingSetSize! / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  String get formattedStartTime {
    if (startTime == null) return '';

    // Handle /Date(1234567890)/ format
    if (startTime!.startsWith('/Date(') && startTime!.endsWith(')/')) {
      try {
        final milliseconds = int.parse(
          startTime!.substring(6, startTime!.length - 2),
        );
        final date = DateTime.fromMillisecondsSinceEpoch(milliseconds);
        return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} '
            '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}:${date.second.toString().padLeft(2, '0')}';
      } catch (e) {
        return startTime!;
      }
    }

    return startTime!;
  }

  String get privilegeLevel {
    if (isElevated == null) return 'Unknown';
    return isElevated! ? 'Administrator' : 'Standard User';
  }

  String get formattedCpu {
    if (cpuUsage == null) return 'N/A';
    return '${cpuUsage!.toStringAsFixed(1)}%';
  }

  @override
  String toString() => '$processName (PID: $pid)';
}

/// Service to detect which processes are using a specific file
class FileHandleService {
  /// Find all processes that have handles to the specified file path
  /// Uses NtQuerySystemInformation to enumerate all system handles
  Future<List<ProcessInfo>> findProcessesUsingFile(String filePath) async {
    final processes = <ProcessInfo>[];

    try {
      // Normalize the file path
      final targetPath = File(filePath).absolute.path;

      // Use SysInternals Handle utility - the most reliable tool for this
      // Download if not present
      await _ensureHandleUtilityExists();

      final handleExe = _getHandleUtilityPath();
      final result = await Process.run(handleExe, [
        '-nobanner',
        '-accepteula',
        targetPath,
      ]);

      if (result.exitCode == 0) {
        final output = result.stdout.toString();

        // Parse Handle.exe output format:
        // processname.exe       pid: 1234   type: File   123ABC: C:\path\to\file
        final lines = output.split('\n');
        final pidPattern = RegExp(r'\s+pid:\s*(\d+)');
        
        for (int i = 0; i < lines.length; i++) {
          final line = lines[i].trim();
          
          // Check if this line contains a PID
          final pidMatch = pidPattern.firstMatch(line);
          if (pidMatch != null) {
            final pid = int.parse(pidMatch.group(1)!);

            // Extract process name from beginning of line
            final processName = line.split(RegExp(r'\s+pid:'))[0].trim();

            // Get process details
            if (!processes.any((p) => p.pid == pid)) {
              final procInfo = await _getProcessDetailsByPid(pid);
              if (procInfo != null) {
                processes.add(procInfo);
              } else {
                // Fallback: add with just name and PID
                processes.add(
                  ProcessInfo(
                    pid: pid,
                    processName: processName.replaceAll('.exe', ''),
                    executablePath: null,
                  ),
                );
              }
            }
          }
        }
      }
    } catch (e) {
      // debugPrint('Error finding processes: $e');
    }

    return processes;
  }

  Map<String, dynamic> _parseJsonObject(String json) {
    try {
      return _jsonDecode(json) as Map<String, dynamic>;
    } catch (e) {
      return {};
    }
  }

  dynamic _jsonDecode(String source) {
    return jsonDecode(source);
  }

  /// Get path to Handle.exe utility
  String _getHandleUtilityPath() {
    // Store in app's temp directory
    final tempDir = Directory.systemTemp.path;
    return '$tempDir\\Handle.exe';
  }

  /// Ensure Handle.exe exists, download if necessary
  Future<void> _ensureHandleUtilityExists() async {
    final handlePath = _getHandleUtilityPath();
    final handleFile = File(handlePath);

    if (handleFile.existsSync()) {
      return; // Already exists
    }

    try {
      // Download from SysInternals
      final result = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        '''
\$url = "https://live.sysinternals.com/handle.exe"
\$output = "$handlePath"
Invoke-WebRequest -Uri \$url -OutFile \$output -UseBasicParsing
          ''',
      ]);

      if (result.exitCode != 0) {
        throw Exception(
          'Failed to download Handle.exe: ${result.stderr}',
        );
      }

      // Verify the file was actually downloaded
      if (!handleFile.existsSync()) {
        throw Exception('Handle.exe was not created after download');
      }
    } catch (e) {
      throw Exception(
        'Error downloading Handle.exe: $e. Please check your internet connection.',
      );
    }
  }

  /// Get detailed process information by PID (internal)
  Future<ProcessInfo?> _getProcessDetailsByPid(int pid) async {
    try {
      final result = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        '''
\$proc = Get-Process -Id $pid -ErrorAction SilentlyContinue
if (\$proc) {
  \$isElevated = \$false
  try {
    \$processHandle = [System.Diagnostics.Process]::GetProcessById($pid)
    \$isElevated = \$processHandle.StartInfo.Verb -eq "runas" -or (New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  } catch {}
  
  \$userName = try { (Get-WmiObject Win32_Process -Filter "ProcessId = $pid").GetOwner().User } catch { \$null }
  \$domain = try { (Get-WmiObject Win32_Process -Filter "ProcessId = $pid").GetOwner().Domain } catch { \$null }
  \$fullUserName = if (\$userName -and \$domain) { "\$domain\\\$userName" } else { \$userName }
  
  \$parentProc = try { Get-Process -Id \$proc.Parent.Id -ErrorAction SilentlyContinue } catch { \$null }
  \$cmdLine = try { (Get-WmiObject Win32_Process -Filter "ProcessId = $pid").CommandLine } catch { \$null }
  
  [PSCustomObject]@{
    Id = \$proc.Id
    Name = \$proc.Name
    Path = \$proc.Path
    MainWindowTitle = \$proc.MainWindowTitle
    WorkingSet64 = \$proc.WorkingSet64
    StartTime = \$proc.StartTime
    Description = \$proc.MainModule.FileVersionInfo.FileDescription
    Company = \$proc.MainModule.FileVersionInfo.CompanyName
    Product = \$proc.MainModule.FileVersionInfo.ProductName
    FileVersion = \$proc.MainModule.FileVersionInfo.FileVersion
    IsElevated = \$isElevated
    UserName = \$fullUserName
    ParentProcessId = \$proc.Parent.Id
    ParentProcessName = \$parentProc.Name
    ThreadCount = \$proc.Threads.Count
    HandleCount = \$proc.HandleCount
    CPU = \$proc.CPU
    CommandLine = \$cmdLine
  } | ConvertTo-Json
}
        ''',
      ]);

      if (result.exitCode == 0 && result.stdout.toString().trim().isNotEmpty) {
        final jsonData = _parseJsonObject(result.stdout.toString().trim());
        return ProcessInfo(
          pid: jsonData['Id'] as int,
          processName: jsonData['Name'] as String,
          executablePath: jsonData['Path'] as String?,
          windowTitle:
              (jsonData['MainWindowTitle'] as String?)?.isNotEmpty == true
              ? jsonData['MainWindowTitle'] as String
              : null,
          workingSetSize: jsonData['WorkingSet64'] as int?,
          startTime: jsonData['StartTime'] as String?,
          description: jsonData['Description'] as String?,
          company: jsonData['Company'] as String?,
          product: jsonData['Product'] as String?,
          fileVersion: jsonData['FileVersion'] as String?,
          isElevated: jsonData['IsElevated'] as bool?,
          userName: jsonData['UserName'] as String?,
          parentProcessId: jsonData['ParentProcessId'] as int?,
          parentProcessName: jsonData['ParentProcessName'] as String?,
          threadCount: jsonData['ThreadCount'] as int?,
          handleCount: jsonData['HandleCount'] as int?,
          cpuUsage: (jsonData['CPU'] as num?)?.toDouble(),
          commandLine: jsonData['CommandLine'] as String?,
        );
      }
    } catch (e) {
      // Process may have exited
    }
    return null;
  }

  /// Public wrapper to get detailed process information by PID.
  Future<ProcessInfo?> getProcessDetailsByPid(int pid) async {
    return _getProcessDetailsByPid(pid);
  }

  /// Refresh details for a list of processes by PID without
  /// re-running the full Handle.exe scan. Any processes that
  /// have exited will be omitted from the returned list.
  Future<List<ProcessInfo>> refreshProcessDetails(
    List<ProcessInfo> current,
  ) async {
    final refreshed = <ProcessInfo>[];

    for (final proc in current) {
      final updated = await _getProcessDetailsByPid(proc.pid);
      if (updated != null) {
        refreshed.add(updated);
      }
      // If null, the process likely exited; we just drop it.
    }

    return refreshed;
  }

  /// Kill a process by PID (use with caution!)
  Future<bool> terminateProcess(int pid) async {
    try {
      final result = await Process.run('taskkill', [
        '/F',
        '/PID',
        pid.toString(),
      ]);
      return result.exitCode == 0;
    } catch (e) {
      // debugPrint('Error terminating process: $e');
      return false;
    }
  }
}
