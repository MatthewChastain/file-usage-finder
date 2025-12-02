import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;

class FileBrowser extends StatefulWidget {
  final String? initialDirectory;

  const FileBrowser({super.key, this.initialDirectory});

  @override
  State<FileBrowser> createState() => _FileBrowserState();
}

class _FileBrowserState extends State<FileBrowser> {
  late String _currentPath;
  List<FileSystemEntity> _items = [];
  int _selectedIndex = 0;

  final ScrollController _scrollController = ScrollController();
  final TextEditingController _pathController = TextEditingController();
  final FocusNode _listFocusNode = FocusNode();
  final FocusNode _pathFocusNode = FocusNode();

  // History
  List<String> _history = [];
  int _historyIndex = -1;

  // Search buffer for type-to-select
  String _searchBuffer = '';
  Timer? _searchResetTimer;

  void _resetSearchBuffer() {
    _searchResetTimer?.cancel();
    _searchResetTimer = null;
    _searchBuffer = '';
  }

  @override
  void initState() {
    super.initState();
    _currentPath = widget.initialDirectory ?? _getDefaultPath();
    // Normalize path
    _currentPath = path.normalize(_currentPath);
    if (!_currentPath.endsWith(path.separator) &&
        Platform.isWindows &&
        _currentPath.length == 2 &&
        _currentPath[1] == ':') {
      _currentPath += path.separator; // Ensure C: becomes C:\
    }

    _pathController.text = _currentPath;
    // Defer loading to next frame to ensure context is available if needed, though not strictly necessary here
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDirectory(addToHistory: true);
      _listFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _pathController.dispose();
    _listFocusNode.dispose();
    _pathFocusNode.dispose();
    _searchResetTimer?.cancel();
    super.dispose();
  }

  String _getDefaultPath() {
    if (Platform.isWindows) {
      return 'C:${path.separator}';
    }
    return path.separator;
  }

  Future<void> _loadDirectory({bool addToHistory = false}) async {
    // When changing directories, reset any in-progress type-to-select buffer
    // so the user can immediately start a fresh search in the new location
    // without waiting for the debounce timer from the previous directory.
    _resetSearchBuffer();

    if (addToHistory) {
      // Truncate forward history
      if (_historyIndex < _history.length - 1) {
        _history = _history.sublist(0, _historyIndex + 1);
      }
      _history.add(_currentPath);
      _historyIndex = _history.length - 1;
    }

    try {
      final dir = Directory(_currentPath);
      if (!await dir.exists()) {
        throw FileSystemException('Directory not found', _currentPath);
      }

      // Load asynchronously to prevent UI freeze
      final List<FileSystemEntity> items = await dir.list().toList();

      items.sort((a, b) {
        // Sort directories first, then files
        // Case-insensitive sort for names
        final aIsDir = a is Directory;
        final bIsDir = b is Directory;
        if (aIsDir && !bIsDir) return -1;
        if (!aIsDir && bIsDir) return 1;
        return path
            .basename(a.path)
            .toLowerCase()
            .compareTo(path.basename(b.path).toLowerCase());
      });

      if (mounted) {
        setState(() {
          _items = items;
          _pathController.text = _currentPath;
          _selectedIndex = 0; // Reset selection
        });

        if (_scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _navigateUp() {
    final parent = Directory(_currentPath).parent;
    if (parent.path != _currentPath) {
      _currentPath = parent.path;
      _loadDirectory(addToHistory: true);
      _listFocusNode.requestFocus();
    }
  }

  void _navigateBack() {
    if (_historyIndex > 0) {
      _historyIndex--;
      _currentPath = _history[_historyIndex];
      _loadDirectory(addToHistory: false);
      _listFocusNode.requestFocus();
    }
  }

  void _navigateForward() {
    if (_historyIndex < _history.length - 1) {
      _historyIndex++;
      _currentPath = _history[_historyIndex];
      _loadDirectory(addToHistory: false);
      _listFocusNode.requestFocus();
    }
  }

  void _navigateInto(FileSystemEntity entity) {
    if (entity is Directory) {
      _currentPath = entity.path;
      _loadDirectory(addToHistory: true);
      _listFocusNode.requestFocus();
    } else {
      // Select file
      Navigator.of(context).pop(entity.path);
    }
  }

  void _scrollToSelected() {
    if (!_scrollController.hasClients || _items.isEmpty) return;

    const itemHeight = 32.0; // Approximate height of ListTile
    final viewportHeight = _scrollController.position.viewportDimension;
    final scrollOffset = _scrollController.offset;
    final itemTop = _selectedIndex * itemHeight;
    final itemBottom = itemTop + itemHeight;

    if (itemTop < scrollOffset) {
      // Scroll so item is centered or at least visible
      final target = itemTop - (viewportHeight / 2) + (itemHeight / 2);
      _scrollController.jumpTo(
        target.clamp(0.0, _scrollController.position.maxScrollExtent),
      );
    } else if (itemBottom > scrollOffset + viewportHeight) {
      // Scroll so item is centered or at least visible
      final target = itemBottom - (viewportHeight / 2) - (itemHeight / 2);
      _scrollController.jumpTo(
        target.clamp(0.0, _scrollController.position.maxScrollExtent),
      );
    } else {
      // Even if it is visible, we might want to center it if it's too close to edge?
      // For now, let's always center on selection change if we are scrolling
      final target = itemTop - (viewportHeight / 2) + (itemHeight / 2);
      _scrollController.animateTo(
        target.clamp(0.0, _scrollController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  KeyEventResult _handleListKey(FocusNode node, KeyEvent event) {
    if (_items.isEmpty) return KeyEventResult.ignored;

    // Handle navigation keys (Up/Down) for both KeyDown and KeyRepeat events
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
        setState(() {
          _selectedIndex = (_selectedIndex + 1).clamp(0, _items.length - 1);
        });
        _scrollToSelected();
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        setState(() {
          _selectedIndex = (_selectedIndex - 1).clamp(0, _items.length - 1);
        });
        _scrollToSelected();
        return KeyEventResult.handled;
      }
    }

    // Handle action keys (Enter, Backspace) only on KeyDown to prevent accidental multiple triggers
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.enter) {
        _navigateInto(_items[_selectedIndex]);
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.backspace) {
        _navigateUp();
        return KeyEventResult.handled;
      }

      // Type-to-select handling
      if (event.character != null && event.character!.isNotEmpty) {
        // Only accept standard printable characters
        final char = event.character!;
        // Simple regex for printable characters (letters, numbers, symbols, space)
        if (RegExp(r'^[\x20-\x7E]$').hasMatch(char)) {
          _handleTypeToSelect(char);
          return KeyEventResult.handled;
        }
      }
    }

    return KeyEventResult.ignored;
  }

  void _handleTypeToSelect(String char) {
    _searchResetTimer?.cancel();
    _searchBuffer += char.toLowerCase();

    _searchResetTimer = Timer(const Duration(milliseconds: 1000), () {
      _searchBuffer = '';
    });

    // Find first item matching the buffer
    for (int i = 0; i < _items.length; i++) {
      final name = path.basename(_items[i].path).toLowerCase();
      if (name.startsWith(_searchBuffer)) {
        setState(() {
          _selectedIndex = i;
        });
        _scrollToSelected();
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Container(
        width: 800,
        height: 600,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: Theme.of(context).colorScheme.surface,
        ),
        child: Column(
          children: [
            // Top Bar
            Container(
              padding: const EdgeInsets.all(8.0),
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[850] : Colors.grey[100],
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(12),
                ),
                border: Border(
                  bottom: BorderSide(
                    color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                  ),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: _historyIndex > 0 ? _navigateBack : null,
                    tooltip: 'Back',
                  ),
                  IconButton(
                    icon: const Icon(Icons.arrow_forward),
                    onPressed: _historyIndex < _history.length - 1
                        ? _navigateForward
                        : null,
                    tooltip: 'Forward',
                  ),
                  IconButton(
                    icon: const Icon(Icons.arrow_upward),
                    onPressed: _navigateUp,
                    tooltip: 'Up',
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _pathController,
                      focusNode: _pathFocusNode,
                      decoration: InputDecoration(
                        hintText: 'Path',
                        isDense: true,
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        fillColor: isDark 
                            ? Colors.grey[900] 
                            : Colors.white,
                        filled: true,
                      ),
                      onSubmitted: (value) {
                        final target = value.trim();
                        if (target.isEmpty) return;

                        if (FileSystemEntity.isDirectorySync(target)) {
                          _currentPath = target;
                          _loadDirectory(addToHistory: true);
                          _listFocusNode.requestFocus();
                        } else if (FileSystemEntity.isFileSync(target)) {
                          Navigator.of(context).pop(target);
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Path not found')),
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    onPressed: () => _loadDirectory(addToHistory: false),
                    tooltip: 'Refresh',
                  ),
                ],
              ),
            ),

            // List Content
            Expanded(
              child: Focus(
                focusNode: _listFocusNode,
                onKeyEvent: _handleListKey,
                autofocus: true,
                child: Builder(
                  builder: (context) {
                    final hasFocus = Focus.of(context).hasFocus;

                    if (_items.isEmpty) {
                      return const Center(child: Text('Empty directory'));
                    }

                    return ListView.builder(
                      controller: _scrollController,
                      itemCount: _items.length,
                      itemExtent:
                          32.0, // Fixed height for performance and scrolling math
                      itemBuilder: (context, index) {
                        final item = _items[index];
                        final isSelected = index == _selectedIndex;
                        final isDirectory = item is Directory;
                        final name = path.basename(item.path);

                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedIndex = index;
                            });
                            _listFocusNode.requestFocus();
                          },
                          onDoubleTap: () {
                            _navigateInto(item);
                          },
                          child: Container(
                            color: isSelected
                                ? (hasFocus
                                      ? (isDark ? Colors.blue[900] : Colors.blue[100])
                                      : (isDark ? Colors.grey[800] : Colors.grey[200]))
                                : Colors.transparent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12.0,
                            ),
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                Icon(
                                  isDirectory
                                      ? Icons.folder
                                      : Icons.description,
                                  color: isDirectory
                                      ? Colors.amber
                                      : (isDark ? Colors.grey[400] : Colors.grey[600]),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: isSelected
                                          ? FontWeight.w500
                                          : FontWeight.normal,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),

            // Bottom Bar
            Container(
              padding: const EdgeInsets.all(16.0),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${_items.length} items',
                    style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          if (_items.isNotEmpty) {
                            _navigateInto(_items[_selectedIndex]);
                          }
                        },
                        child: const Text('Open'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
