import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'services/file_handle_service.dart';
import 'widgets/file_browser.dart';
import 'widgets/file_info_panel.dart';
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
  Timer? _autoRefreshTimer;

  @override
  void initState() {
    super.initState();
    // Start auto-refresh if enabled
    if (widget.themeProvider.autoRefreshEnabled) {
      _startAutoRefresh();
    }
  }

  @override
  void dispose() {
    _filePathController.dispose();
    _autoRefreshTimer?.cancel();
    super.dispose();
  }
  
  void _startAutoRefresh() {
    _autoRefreshTimer?.cancel();
    if (_selectedFilePath != null) {
      _autoRefreshTimer = Timer.periodic(
        Duration(seconds: widget.themeProvider.refreshInterval),
        (_) => _scanForProcesses(),
      );
    }
  }
  
  void _stopAutoRefresh() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
  }
  
  void _toggleAutoRefresh() {
    final newState = !widget.themeProvider.autoRefreshEnabled;
    widget.themeProvider.setAutoRefreshEnabled(newState);
    
    if (newState) {
      _startAutoRefresh();
      _showMessage('Auto-refresh enabled');
    } else {
      _stopAutoRefresh();
      _showMessage('Auto-refresh disabled');
    }
  }

  Future<void> _pickFile() async {
    final result = await showDialog<String>(
      context: context,
      builder: (context) => const FileBrowser(),
    );

    if (result != null) {
      _setFilePath(result);
    }
  }

  void _setFilePath(String path) {
    setState(() {
      _selectedFilePath = path;
      _filePathController.text = path;
      _processes = [];
    });
    // Add to recent files
    widget.themeProvider.addRecentFile(path);
    // Restart auto-refresh if enabled
    if (widget.themeProvider.autoRefreshEnabled) {
      _startAutoRefresh();
    }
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
        _isScanning = false;
      });

      if (processes.isEmpty && !widget.themeProvider.autoRefreshEnabled) {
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
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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

    final buffer = StringBuffer();
    buffer.writeln('File Usage Finder - Scan Results');
    buffer.writeln('='* 50);
    buffer.writeln('Target File: $_selectedFilePath');
    buffer.writeln('Scan Date: ${DateTime.now()}');
    buffer.writeln('Total Processes: ${_processes.length}');
    buffer.writeln('\n');

    for (final process in _processes) {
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
      final outputDir = Directory('output');
      if (!await outputDir.exists()) {
        await outputDir.create();
      }

      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final fileName = 'scan_results_$timestamp.txt';
      final file = File('output/$fileName');
      await file.writeAsString(buffer.toString());

      _showMessage('Results exported to $fileName');
    } catch (e) {
      _showMessage('Error exporting results: $e');
    }
  }

  String _formatDuration(String? startTimeString) {
    if (startTimeString == null) return 'Unknown';
    
    // Parse the start time (could be in /Date()/ format or ISO format)
    DateTime? startTime;
    if (startTimeString.startsWith('/Date(') && startTimeString.endsWith(')/')) {
      try {
        final milliseconds = int.parse(
          startTimeString.substring(6, startTimeString.length - 2),
        );
        startTime = DateTime.fromMillisecondsSinceEpoch(milliseconds);
      } catch (e) {
        return 'Unknown';
      }
    }
    
    if (startTime == null) return 'Unknown';
    
    final duration = DateTime.now().difference(startTime);
    if (duration.inDays > 0) {
      return '${duration.inDays}d ${duration.inHours % 24}h';
    } else if (duration.inHours > 0) {
      return '${duration.inHours}h ${duration.inMinutes % 60}m';
    } else if (duration.inMinutes > 0) {
      return '${duration.inMinutes}m';
    }
    return '${duration.inSeconds}s';
  }

  Widget _buildInfoRow(String label, String value, IconData icon) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 16,
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(value, style: const TextStyle(fontSize: 13)),
            ],
          ),
        ),
      ],
    );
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
                widget.themeProvider.autoRefreshEnabled
                    ? Icons.refresh
                    : Icons.refresh_outlined,
              ),
              tooltip: widget.themeProvider.autoRefreshEnabled
                  ? 'Auto-Refresh ON (${widget.themeProvider.refreshInterval}s)'
                  : 'Auto-Refresh OFF',
              onPressed: _toggleAutoRefresh,
            ),
            IconButton(
              icon: Icon(
                widget.themeProvider.themeMode == ThemeMode.dark
                    ? Icons.dark_mode
                    : widget.themeProvider.themeMode == ThemeMode.light
                        ? Icons.light_mode
                        : Icons.brightness_auto,
              ),
              tooltip: widget.themeProvider.themeMode == ThemeMode.dark
                  ? 'Dark Mode (click for System)'
                  : widget.themeProvider.themeMode == ThemeMode.light
                      ? 'Light Mode (click for Dark)'
                      : 'System Mode (click for Light)',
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
                            onSelected: _setFilePath,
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
                              ).toList(),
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
                                });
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
            const SizedBox(height: 8),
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
                        return Card(
                          elevation: 2,
                          margin: const EdgeInsets.symmetric(
                            vertical: 4,
                            horizontal: 0,
                          ),
                          child: ExpansionTile(
                            leading: const Icon(
                              Icons.apps,
                              size: 32,
                              color: Colors.blue,
                            ),
                            title: Text(
                              process.description ?? process.processName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            subtitle: Wrap(
                              spacing: 8,
                              children: [
                                Text('PID: ${process.pid}'),
                                if (process.workingSetSize != null)
                                  Text('• Memory: ${process.formattedMemory}'),
                                if (process.startTime != null)
                                  Text('• Running: ${_formatDuration(process.startTime)}'),
                              ],
                            ),
                            trailing: IconButton(
                              icon: const Icon(
                                Icons.close,
                                color: Colors.red,
                              ),
                              tooltip: 'Terminate Process',
                              onPressed: () => _terminateProcess(process),
                            ),
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildInfoRow(
                                      'Process ID',
                                      process.pid.toString(),
                                      Icons.tag,
                                    ),
                                    const SizedBox(height: 8),
                                    if (process.description != null &&
                                        process.description !=
                                            process.processName)
                                      _buildInfoRow(
                                        'Process Name',
                                        process.processName,
                                        Icons.terminal,
                                      ),
                                    if (process.description != null &&
                                        process.description !=
                                            process.processName)
                                      const SizedBox(height: 8),
                                    if (process.isElevated != null)
                                      _buildInfoRow(
                                        'Privilege Level',
                                        process.privilegeLevel,
                                        process.isElevated!
                                            ? Icons.admin_panel_settings
                                            : Icons.person,
                                      ),
                                    if (process.isElevated != null)
                                      const SizedBox(height: 8),
                                    if (process.userName != null)
                                      _buildInfoRow(
                                        'User',
                                        process.userName!,
                                        Icons.account_circle,
                                      ),
                                    if (process.userName != null)
                                      const SizedBox(height: 8),
                                    if (process.cpuUsage != null)
                                      _buildInfoRow(
                                        'CPU Usage',
                                        process.formattedCpu,
                                        Icons.speed,
                                      ),
                                    if (process.cpuUsage != null)
                                      const SizedBox(height: 8),
                                    if (process.threadCount != null)
                                      _buildInfoRow(
                                        'Threads',
                                        process.threadCount.toString(),
                                        Icons.linear_scale,
                                      ),
                                    if (process.threadCount != null)
                                      const SizedBox(height: 8),
                                    if (process.handleCount != null)
                                      _buildInfoRow(
                                        'Handles',
                                        process.handleCount.toString(),
                                        Icons.link,
                                      ),
                                    if (process.handleCount != null)
                                      const SizedBox(height: 8),
                                    if (process.parentProcessName != null)
                                      _buildInfoRow(
                                        'Parent Process',
                                        '${process.parentProcessName} (${process.parentProcessId})',
                                        Icons.account_tree,
                                      ),
                                    if (process.parentProcessName != null)
                                      const SizedBox(height: 8),
                                    if (process.product != null)
                                      _buildInfoRow(
                                        'Product',
                                        process.product!,
                                        Icons.inventory_2,
                                      ),
                                    if (process.product != null)
                                      const SizedBox(height: 8),
                                    if (process.fileVersion != null)
                                      _buildInfoRow(
                                        'Version',
                                        process.fileVersion!,
                                        Icons.info,
                                      ),
                                    if (process.fileVersion != null)
                                      const SizedBox(height: 8),
                                    if (process.company != null)
                                      _buildInfoRow(
                                        'Company',
                                        process.company!,
                                        Icons.business,
                                      ),
                                    if (process.company != null)
                                      const SizedBox(height: 8),
                                    if (process.windowTitle != null)
                                      _buildInfoRow(
                                        'Window Title',
                                        process.windowTitle!,
                                        Icons.window,
                                      ),
                                    if (process.windowTitle != null)
                                      const SizedBox(height: 8),
                                    if (process.executablePath != null)
                                      _buildInfoRow(
                                        'Executable Path',
                                        process.executablePath!,
                                        Icons.folder_open,
                                      ),
                                    if (process.executablePath != null)
                                      const SizedBox(height: 8),
                                    if (process.startTime != null)
                                      _buildInfoRow(
                                        'Started',
                                        process.formattedStartTime,
                                        Icons.access_time,
                                      ),
                                    if (process.startTime != null)
                                      const SizedBox(height: 8),
                                    if (process.commandLine != null &&
                                        process.commandLine!.isNotEmpty)
                                      _buildInfoRow(
                                        'Command Line',
                                        process.commandLine!,
                                        Icons.code,
                                      ),
                                    if (process.commandLine != null &&
                                        process.commandLine!.isNotEmpty)
                                      const SizedBox(height: 16),
                                    // Quick Copy Buttons
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        ElevatedButton.icon(
                                          onPressed: () => _copyToClipboard(
                                            process.pid.toString(),
                                            'PID',
                                          ),
                                          icon: const Icon(Icons.copy, size: 16),
                                          label: const Text('Copy PID'),
                                          style: ElevatedButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 8,
                                            ),
                                          ),
                                        ),
                                        if (process.executablePath != null)
                                          ElevatedButton.icon(
                                            onPressed: () => _copyToClipboard(
                                              process.executablePath!,
                                              'Path',
                                            ),
                                            icon: const Icon(Icons.copy, size: 16),
                                            label: const Text('Copy Path'),
                                            style: ElevatedButton.styleFrom(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 8,
                                              ),
                                            ),
                                          ),
                                        if (process.commandLine != null &&
                                            process.commandLine!.isNotEmpty)
                                          ElevatedButton.icon(
                                            onPressed: () => _copyToClipboard(
                                              process.commandLine!,
                                              'Command Line',
                                            ),
                                            icon: const Icon(Icons.copy, size: 16),
                                            label: const Text('Copy Command'),
                                            style: ElevatedButton.styleFrom(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 8,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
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
