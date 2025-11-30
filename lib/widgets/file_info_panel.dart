import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;

class FileInfoPanel extends StatefulWidget {
  final String filePath;

  const FileInfoPanel({super.key, required this.filePath});

  @override
  State<FileInfoPanel> createState() => _FileInfoPanelState();
}

class _FileInfoPanelState extends State<FileInfoPanel> {
  late Future<Map<String, String>> _fileInfoFuture;

  @override
  void initState() {
    super.initState();
    _fileInfoFuture = _getFileInfo();
  }

  @override
  void didUpdateWidget(covariant FileInfoPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filePath != widget.filePath) {
      _fileInfoFuture = _getFileInfo();
    }
  }

  Future<Map<String, String>> _getFileInfo() async {
    try {
      // Detect whether the path is a file, folder, or missing
      final entityType = await FileSystemEntity.type(widget.filePath, followLinks: true);

      // Format file size
      String formatSize(int bytes) {
        if (bytes < 1024) return '$bytes B';
        if (bytes < 1024 * 1024) {
          return '${(bytes / 1024).toStringAsFixed(1)} KB';
        }
        if (bytes < 1024 * 1024 * 1024) {
          return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
        }
        return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
      }

      // Format date
      String formatDate(DateTime date) {
        return '${date.year}-${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')} '
            '${date.hour.toString().padLeft(2, '0')}:'
            '${date.minute.toString().padLeft(2, '0')}:'
            '${date.second.toString().padLeft(2, '0')}';
      }

      switch (entityType) {
        case FileSystemEntityType.directory:
          final dir = Directory(widget.filePath);
          final stat = await dir.stat();
          final modified = stat.modified;

          // Count immediate children (not recursive) for a quick overview
          final children = await dir.list(followLinks: false).toList();
          final folderCount = children.whereType<Directory>().length;
          final fileCount = children.length - folderCount;

          return {
            'Name': path.basename(widget.filePath),
            'Type': 'Folder',
            'Modified': formatDate(modified),
            'Items': '${children.length} items ($fileCount files, $folderCount folders)',
          };

        case FileSystemEntityType.file:
          final file = File(widget.filePath);
          final stat = await file.stat();
          final size = stat.size;
          final modified = stat.modified;

          final extension = path.extension(widget.filePath);
          final typeLabel = extension.isEmpty
              ? 'File'
              : '${extension.substring(1).toUpperCase()} File';

          return {
            'Name': path.basename(widget.filePath),
            'Size': formatSize(size),
            'Modified': formatDate(modified),
            'Type': typeLabel,
          };

        case FileSystemEntityType.notFound:
          return {
            'Name': path.basename(widget.filePath),
            'Type': 'Not Found',
            'Error': 'The path does not exist on disk',
          };

        default:
          return {
            'Name': path.basename(widget.filePath),
            'Type': 'Unknown',
          };
      }
    } catch (e) {
      return {'Error': 'Unable to read file or folder information'};
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return FutureBuilder<Map<String, String>>(
      future: _fileInfoFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          );
        }
        
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const SizedBox.shrink();
        }
        
        final info = snapshot.data!;
        
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 16,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'File Information',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: isDark ? Colors.grey[300] : Colors.grey[700],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: info.entries.map((entry) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${entry.key}: ',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                          ),
                        ),
                        Text(
                          entry.value,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
