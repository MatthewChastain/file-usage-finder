import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/file_handle_service.dart';

class ProcessCard extends StatefulWidget {
  final ProcessInfo initialInfo;
  final FileHandleService service;
  final VoidCallback? onExited;
  final Future<void> Function(ProcessInfo process)? onTerminate;
  final Future<void> Function(String text, String label)? onCopy;

  const ProcessCard({
    super.key,
    required this.initialInfo,
    required this.service,
    this.onExited,
    this.onTerminate,
    this.onCopy,
  });

  @override
  State<ProcessCard> createState() => _ProcessCardState();
}

class _ProcessCardState extends State<ProcessCard> {
  late ProcessInfo _info;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _info = widget.initialInfo;

    // Per-process 1s refresh of details.
    _timer = Timer.periodic(const Duration(seconds: 1), (_) async {
      final updated = await widget.service.getProcessDetailsByPid(_info.pid);
      if (!mounted) return;
      if (updated == null) {
        // Process has exited; notify parent and stop.
        _timer?.cancel();
        widget.onExited?.call();
      } else {
        setState(() {
          _info = updated;
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatDuration(String? startTimeString) {
    if (startTimeString == null) return 'Unknown';

    DateTime? startTime;
    if (startTimeString.startsWith('/Date(') &&
        startTimeString.endsWith(')/')) {
      try {
        final milliseconds = int.parse(
          startTimeString.substring(6, startTimeString.length - 2),
        );
        startTime =
            DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: false);
      } catch (_) {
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

  Future<void> _copyToClipboard(String text, String label) async {
    // Delegate to parent when provided so it can surface status messaging.
    if (widget.onCopy != null) {
      await widget.onCopy!(text, label);
    } else {
      await Clipboard.setData(ClipboardData(text: text));
    }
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
              Text(
                value,
                style: const TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      key: ValueKey(_info.pid),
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
          _info.description ?? _info.processName,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
        subtitle: Wrap(
          spacing: 8,
          children: [
            Text('PID: ${_info.pid}'),
            if (_info.workingSetSize != null)
              Text('• Memory: ${_info.formattedMemory}'),
            if (_info.startTime != null)
              Text('• Running: ${_formatDuration(_info.startTime)}'),
          ],
        ),
        trailing: IconButton(
          icon: const Icon(
            Icons.close,
            color: Colors.red,
          ),
          tooltip: 'Terminate Process',
          onPressed: widget.onTerminate == null
              ? null
              : () async {
                  await widget.onTerminate!(_info);
                },
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildInfoRow(
                  'Process ID',
                  _info.pid.toString(),
                  Icons.tag,
                ),
                const SizedBox(height: 8),
                if (_info.description != null &&
                    _info.description != _info.processName)
                  _buildInfoRow(
                    'Process Name',
                    _info.processName,
                    Icons.terminal,
                  ),
                if (_info.description != null &&
                    _info.description != _info.processName)
                  const SizedBox(height: 8),
                if (_info.isElevated != null)
                  _buildInfoRow(
                    'Privilege Level',
                    _info.privilegeLevel,
                    _info.isElevated!
                        ? Icons.admin_panel_settings
                        : Icons.person,
                  ),
                if (_info.isElevated != null) const SizedBox(height: 8),
                if (_info.userName != null)
                  _buildInfoRow(
                    'User',
                    _info.userName!,
                    Icons.account_circle,
                  ),
                if (_info.userName != null) const SizedBox(height: 8),
                if (_info.cpuUsage != null)
                  _buildInfoRow(
                    'CPU Usage',
                    _info.formattedCpu,
                    Icons.speed,
                  ),
                if (_info.cpuUsage != null) const SizedBox(height: 8),
                if (_info.threadCount != null)
                  _buildInfoRow(
                    'Threads',
                    _info.threadCount.toString(),
                    Icons.linear_scale,
                  ),
                if (_info.threadCount != null) const SizedBox(height: 8),
                if (_info.handleCount != null)
                  _buildInfoRow(
                    'Handles',
                    _info.handleCount.toString(),
                    Icons.link,
                  ),
                if (_info.handleCount != null) const SizedBox(height: 8),
                if (_info.parentProcessName != null)
                  _buildInfoRow(
                    'Parent Process',
                    '${_info.parentProcessName} (${_info.parentProcessId})',
                    Icons.account_tree,
                  ),
                if (_info.parentProcessName != null) const SizedBox(height: 8),
                if (_info.product != null)
                  _buildInfoRow(
                    'Product',
                    _info.product!,
                    Icons.inventory_2,
                  ),
                if (_info.product != null) const SizedBox(height: 8),
                if (_info.fileVersion != null)
                  _buildInfoRow(
                    'Version',
                    _info.fileVersion!,
                    Icons.info,
                  ),
                if (_info.fileVersion != null) const SizedBox(height: 8),
                if (_info.company != null)
                  _buildInfoRow(
                    'Company',
                    _info.company!,
                    Icons.business,
                  ),
                if (_info.company != null) const SizedBox(height: 8),
                if (_info.windowTitle != null)
                  _buildInfoRow(
                    'Window Title',
                    _info.windowTitle!,
                    Icons.window,
                  ),
                if (_info.windowTitle != null) const SizedBox(height: 8),
                if (_info.executablePath != null)
                  _buildInfoRow(
                    'Executable Path',
                    _info.executablePath!,
                    Icons.folder_open,
                  ),
                if (_info.executablePath != null) const SizedBox(height: 8),
                if (_info.startTime != null)
                  _buildInfoRow(
                    'Started',
                    _info.formattedStartTime,
                    Icons.access_time,
                  ),
                if (_info.startTime != null) const SizedBox(height: 8),
                if (_info.commandLine != null && _info.commandLine!.isNotEmpty)
                  _buildInfoRow(
                    'Command Line',
                    _info.commandLine!,
                    Icons.code,
                  ),
                if (_info.commandLine != null && _info.commandLine!.isNotEmpty)
                  const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => _copyToClipboard(
                        _info.pid.toString(),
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
                    if (_info.executablePath != null)
                      ElevatedButton.icon(
                        onPressed: () => _copyToClipboard(
                          _info.executablePath!,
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
                    if (_info.commandLine != null &&
                        _info.commandLine!.isNotEmpty)
                      ElevatedButton.icon(
                        onPressed: () => _copyToClipboard(
                          _info.commandLine!,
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
  }
}
