import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:file_selector/file_selector.dart';
import 'services/file_handle_service.dart';
import 'widgets/file_browser.dart';
import 'widgets/file_info_panel.dart';
import 'widgets/process_card.dart';
import 'providers/portable_theme_provider.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final PortableThemeProvider _themeProvider = PortableThemeProvider();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themeProvider,
      builder: (context, child) {
        return MaterialApp(
          title: 'File Usage Finder',
          themeMode: _themeProvider.themeMode,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.blue,
              brightness: Brightness.light,
            ),
            useMaterial3: true,
          ),
          darkTheme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.blue,
              brightness: Brightness.dark,
            ),
            useMaterial3: true,
          ),
          home: FileUsageFinderPage(themeProvider: _themeProvider),
        );
      },
    );
  }
}

class FileUsageFinderPage extends StatefulWidget {
  final PortableThemeProvider themeProvider;
  
  const FileUsageFinderPage({super.key, required this.themeProvider});

  @override
  State<FileUsageFinderPage> createState() => _FileUsageFinderPageState();
}

class _FileUsageFinderPageState extends State<FileUsageFinderPage> {
  final FileHandleService _fileHandleService = FileHandleService();
  final TextEditingController _filePathController = TextEditingController();
  String? _selectedFilePath;
  List<ProcessInfo> _processes = [];
  bool _isScanning = false;
  Timer? _fileMonitorTimer;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
  }

  void _startFileMonitor() {
    _fileMonitorTimer?.cancel();

    // Only monitor when we have a selected file and at least one
    // detected process; this avoids unnecessary work before the
    // first manual scan.
    if (_selectedFilePath == null || _processes.isEmpty) {
      return;
    }

    _fileMonitorTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) async {
        if (!mounted) return;
        if (_selectedFilePath == null) return;
        if (_isScanning) return; // avoid racing with manual scans
        if (_processes.isEmpty) return; // nothing to monitor

        final file = File(_selectedFilePath!);
        if (!await file.exists()) {
          return;
        }

        try {
          final detected = await _fileHandleService
              .findProcessesUsingFile(_selectedFilePath!);

          // Compare PID sets; if unchanged, do nothing to avoid
          // unnecessary rebuilds.
          final currentPids = _processes.map((p) => p.pid).toSet();
          final newPids = detected.map((p) => p.pid).toSet();
          final sameLength = currentPids.length == newPids.length;
          final sameSet = sameLength && currentPids.containsAll(newPids);
          if (sameSet) {
            return;
          }

          setState(() {
            _processes = detected
              ..sort((a, b) {
                final nameA =
                    (a.description ?? a.processName).toLowerCase();
                final nameB =
                    (b.description ?? b.processName).toLowerCase();
                final nameCmp = nameA.compareTo(nameB);
                if (nameCmp != 0) return nameCmp;
                return a.pid.compareTo(b.pid);
              });
          });
        } catch (_) {
          // Ignore background scan errors to avoid user-facing noise.
        }
      },
    );
  }

  void _stopFileMonitor() {
    _fileMonitorTimer?.cancel();
    _fileMonitorTimer = null;
  }

  @override
  void dispose() {
    _stopFileMonitor();
    _filePathController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final result = await showDialog<String>(
      context: context,
      builder: (context) => const FileBrowser(),
    );

    if (result != null) {
      _setFilePath(result);
      // Automatically scan when a file is chosen from the picker.
      await _scanForProcesses();
    }
  }

  void _setFilePath(String path) {
    setState(() {
      _selectedFilePath = path;
      _filePathController.text = path;
      _processes = [];
    });
    _stopFileMonitor();
    // Add to recent files
    widget.themeProvider.addRecentFile(path);
  }
  
  Future<void> _scanForProcesses() async {
    if (_selectedFilePath == null) {
      _showMessage('Please select a file first');
      return;
    }

    // Prevent concurrent scans
    if (_isScanning) {
      return;
    }

    // Validate file exists
    final file = File(_selectedFilePath!);
    if (!await file.exists()) {
      _showMessage('File not found: $_selectedFilePath');
      return;
    }

    setState(() {
      _isScanning = true;
    });

    try {
      final processes = await _fileHandleService.findProcessesUsingFile(
        _selectedFilePath!,
      );

      setState(() {
        _processes = processes;
        _processes.sort((a, b) {
          final nameA = (a.description ?? a.processName).toLowerCase();
          final nameB = (b.description ?? b.processName).toLowerCase();
          final nameCmp = nameA.compareTo(nameB);
          if (nameCmp != 0) return nameCmp;
          return a.pid.compareTo(b.pid);
        });
        _isScanning = false;
      });

      // Start background monitoring so we detect when processes
      // release the file (or new ones acquire it) without the
      // user having to press Scan again.
      _startFileMonitor();

      if (processes.isEmpty) {
        _showMessage('No processes found using this file');
      }
    } catch (e) {
      setState(() {
        _isScanning = false;
      });
      _showMessage('Error scanning: $e');
    }
  }

  Future<void> _terminateProcess(ProcessInfo process) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Termination'),
        content: Text(
          'Are you sure you want to terminate ${process.processName} (PID: ${process.pid})?\n\n'
          'Warning: This will forcefully close the application and may cause data loss.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Terminate'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _fileHandleService.terminateProcess(process.pid);
      if (success) {
        _showMessage('Process terminated successfully');
        _scanForProcesses(); // Refresh the list
      } else {
        _showMessage(
          'Failed to terminate process. You may need administrator privileges.',
        );
      }
    }
  }

  void _showMessage(String message) {
    setState(() {
      _statusMessage = message;
    });
  }

  Future<void> _copyToClipboard(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    _showMessage('$label copied to clipboard');
  }

  Future<void> _openFileLocation(String filePath) async {
    try {
      await Process.run('explorer', ['/select,', filePath]);
    } catch (e) {
      _showMessage('Error opening file location: $e');
    }
  }

  Future<void> _exportResults() async {
    if (_processes.isEmpty) {
      _showMessage('No results to export');
      return;
    }

    // Refresh details before exporting so we capture the latest
    // per-process stats without depending on the UI's per-card state.
    final latestProcesses =
        await _fileHandleService.refreshProcessDetails(_processes);

    if (latestProcesses.isEmpty) {
      _showMessage('No results to export');
      return;
    }

    // Collect machine-level debug information for the export.
    final env = Platform.environment;
    final hostName = Platform.localHostname;
    final os = '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
    final processorCount = Platform.numberOfProcessors;
    final user = [
      if (env['USERDOMAIN'] != null) env['USERDOMAIN'],
      env['USERNAME'],
    ].whereType<String>().join('\\');
    final userProfile = env['USERPROFILE'] ?? env['HOME'] ?? '';
    final currentDir = Directory.current.path;
    final exePath = Platform.resolvedExecutable;

    final now = DateTime.now();

    final buffer = StringBuffer();
    buffer.writeln('File Usage Finder - Scan Results');
    buffer.writeln('=' * 50);
    buffer.writeln('Scan Date: $now');
    buffer.writeln('Target File: $_selectedFilePath');
    buffer.writeln('Total Processes: ${latestProcesses.length}');
    buffer.writeln('');

    buffer.writeln('Machine Information');
    buffer.writeln('-' * 50);
    buffer.writeln('Host Name       : $hostName');
    buffer.writeln('Operating System: $os');
    buffer.writeln('Processors      : $processorCount');
    if (user.isNotEmpty) {
      buffer.writeln('User            : $user');
    }
    if (userProfile.isNotEmpty) {
      buffer.writeln('User Profile    : $userProfile');
    }
    buffer.writeln('Working Dir     : $currentDir');
    buffer.writeln('Executable      : $exePath');
    buffer.writeln('');

    buffer.writeln('Processes');
    buffer.writeln('-' * 50);
    buffer.writeln('');

    for (final process in latestProcesses) {
      buffer.writeln('Process: ${process.description ?? process.processName}');
      buffer.writeln('  PID: ${process.pid}');
      if (process.executablePath != null) {
        buffer.writeln('  Path: ${process.executablePath}');
      }
      if (process.userName != null) {
        buffer.writeln('  User: ${process.userName}');
      }
      if (process.company != null) {
        buffer.writeln('  Company: ${process.company}');
      }
      if (process.product != null) {
        buffer.writeln('  Product: ${process.product}');
      }
      if (process.fileVersion != null) {
        buffer.writeln('  Version: ${process.fileVersion}');
      }
      if (process.workingSetSize != null) {
        buffer.writeln('  Memory: ${process.formattedMemory}');
      }
      buffer.writeln('');
    }

    try {
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final defaultFileName = 'scan_results_$timestamp.txt';

      // Let the user choose where to save the file and what to name it.
      final saveLocation = await getSaveLocation(
        suggestedName: defaultFileName,
        acceptedTypeGroups: [
          const XTypeGroup(label: 'Text Files', extensions: ['txt']),
        ],
      );

      if (saveLocation == null) {
        _showMessage('Export canceled');
        return;
      }

      final file = File(saveLocation.path);
      await file.writeAsString(buffer.toString());

      _showMessage('Results exported to ${path.basename(file.path)}');
    } catch (e) {
      _showMessage('Error exporting results: $e');
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text('File Usage Finder'),
          actions: [
            IconButton(
              icon: Icon(
                widget.themeProvider.themeMode == ThemeMode.dark
                    ? Icons.dark_mode
                    : Icons.light_mode,
              ),
              tooltip: widget.themeProvider.themeMode == ThemeMode.dark
                  ? 'Dark Mode (click for Light)'
                  : 'Light Mode (click for Dark)',
              onPressed: widget.themeProvider.toggleTheme,
            ),
          ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Target File:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        if (widget.themeProvider.recentFiles.isNotEmpty)
                          PopupMenuButton<String>(
                            tooltip: 'Recent Files',
                            icon: const Icon(Icons.history, size: 20),
                            onSelected: (value) async {
                              if (value == '__clear__') {
                                // Handled in onTap of the menu item.
                                return;
                              }
                              _setFilePath(value);
                              // Automatically scan when a recent file is selected.
                              await _scanForProcesses();
                            },
                            itemBuilder: (context) => [
                              ...widget.themeProvider.recentFiles.map(
                                (filePath) => PopupMenuItem(
                                  value: filePath,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        path.basename(filePath),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      Text(
                                        filePath,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey[600],
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const PopupMenuDivider(),
                              PopupMenuItem(
                                value: '__clear__',
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.clear_all,
                                      size: 16,
                                      color: Colors.grey[600],
                                    ),
                                    const SizedBox(width: 8),
                                    const Text('Clear History'),
                                  ],
                                ),
                                onTap: () {
                                  widget.themeProvider.clearRecentFiles();
                                  _showMessage('Recent files cleared');
                                },
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _filePathController,
                            decoration: InputDecoration(
                              hintText: 'Enter file path or browse to select a file...',
                              border: const OutlineInputBorder(),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              suffixIcon: _selectedFilePath != null
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 18),
                                      onPressed: () {
                                        setState(() {
                                          _selectedFilePath = null;
                                          _filePathController.clear();
                                          _processes = [];
                                        });
                                        _stopFileMonitor();
                                      },
                                      tooltip: 'Clear',
                                    )
                                  : null,
                            ),
                            onChanged: (value) {
                              if (value.isNotEmpty) {
                                setState(() {
                                  _selectedFilePath = value;
                                });
                              } else {
                                setState(() {
                                  _selectedFilePath = null;
                                  _processes = [];
                                });
                                _stopFileMonitor();
                              }
                            },
                            onSubmitted: (value) {
                              if (value.isNotEmpty) {
                                _setFilePath(value);
                                _scanForProcesses();
                              }
                            },
                          ),
                        ),
                        if (_selectedFilePath != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: IconButton(
                              icon: const Icon(Icons.folder_open),
                              tooltip: 'Open File Location',
                              onPressed: () => _openFileLocation(_selectedFilePath!),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        ElevatedButton.icon(
                          onPressed: _pickFile,
                          icon: const Icon(Icons.folder_open),
                          label: const Text('Browse Files'),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton.icon(
                          onPressed: _isScanning ? null : _scanForProcesses,
                          icon: _isScanning
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.search),
                          label: Text(
                            _isScanning ? 'Scanning...' : 'Scan',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (_selectedFilePath != null)
              const SizedBox(height: 8),
            if (_selectedFilePath != null)
              FileInfoPanel(filePath: _selectedFilePath!),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Processes Using This File:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                if (_processes.isNotEmpty)
                  ElevatedButton.icon(
                    onPressed: _exportResults,
                    icon: const Icon(Icons.download, size: 16),
                    label: const Text('Export'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            if (_statusMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4.0),
                child: Text(
                  _statusMessage!,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
            const SizedBox(height: 4),
            Expanded(
              child: _processes.isEmpty
                  ? Center(
                      child: Text(
                        _isScanning
                            ? 'Scanning...'
                            : 'No processes found. Select a file and click Scan.',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _processes.length,
                      itemBuilder: (context, index) {
                        final process = _processes[index];
                        return ProcessCard(
                          key: ValueKey(process.pid),
                          initialInfo: process,
                          service: _fileHandleService,
                          onExited: () {
                            setState(() {
                              _processes.removeWhere((p) => p.pid == process.pid);
                            });
                          },
                          onTerminate: _terminateProcess,
                          onCopy: _copyToClipboard,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
