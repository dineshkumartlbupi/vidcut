import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:uuid/uuid.dart';

import '../state/editor_provider.dart';
import '../models/video_clip.dart';
import '../core/constants.dart';
import '../core/sample_assets.dart';
import '../core/theme.dart';
import 'editor_screen.dart';

class _GalleryMediaItem {
  final int id;
  final String path;
  final String title;
  final String bucket;
  final bool isVideo;
  final int durationMs;

  const _GalleryMediaItem({
    required this.id,
    required this.path,
    required this.title,
    required this.bucket,
    required this.isVideo,
    required this.durationMs,
  });

  String get key => 'gal_$id';

  String get formattedDuration {
    final totalSec = (durationMs / 1000).round();
    final m = totalSec ~/ 60;
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

class _SelectedMediaEntry {
  final String key;
  final VideoClip clip;

  const _SelectedMediaEntry({required this.key, required this.clip});
}

class MediaPickerScreen extends StatefulWidget {
  final bool isAddingToCurrentProject;

  const MediaPickerScreen({super.key, this.isAddingToCurrentProject = false});

  @override
  State<MediaPickerScreen> createState() => _MediaPickerScreenState();
}

class _MediaPickerScreenState extends State<MediaPickerScreen> {
  static const MethodChannel _mediaChannel = MethodChannel('com.vidcut.videoeditor/media_engine');

  // Top tabs: 0 = Recent (Device Gallery), 1 = Material (App Default Stock Content)
  int _mainTab = 0;

  // Recent sub-tabs: 0 = VIDEO, 1 = PHOTO, 2 = ALL
  int _recentFilterIndex = 0;

  // Material sub-tabs: 0 = All, 1 = Cinematic, 2 = Nature, 3 = Lifestyle
  int _materialFilterIndex = 0;
  static const List<String> _materialCategories = ['All', 'Cinematic', 'Nature', 'Lifestyle'];

  // Folder dropdown state
  bool _showFolderList = false;
  String _selectedBucket = 'Recent';

  // Gallery state
  bool _isLoadingGallery = true;
  bool _permissionDenied = false;
  List<_GalleryMediaItem> _galleryItems = [];
  final Map<int, String?> _thumbCache = {};
  final Set<int> _loadingThumbs = {};

  // Unified ordered selection (supports mixing gallery videos, photos & material clips)
  final List<_SelectedMediaEntry> _selectedItems = [];
  AspectRatioPreset _selectedRatio = AspectRatioPreset.ratio9_16;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _loadGalleryMedia();
  }

  Future<void> _loadGalleryMedia() async {
    setState(() {
      _isLoadingGallery = true;
      _permissionDenied = false;
    });

    try {
      final List<dynamic>? raw = await _mediaChannel.invokeMethod<List<dynamic>>('getGalleryMedia');
      final parsed = <_GalleryMediaItem>[];
      if (raw != null) {
        for (final entry in raw) {
          final map = Map<String, dynamic>.from(entry as Map);
          parsed.add(
            _GalleryMediaItem(
              id: (map['id'] as num?)?.toInt() ?? 0,
              path: map['path'] as String? ?? '',
              title: map['title'] as String? ?? 'Media',
              bucket: map['bucket'] as String? ?? 'Recent',
              isVideo: map['isVideo'] as bool? ?? true,
              durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
            ),
          );
        }
      }
      if (mounted) {
        setState(() {
          _galleryItems = parsed;
          _isLoadingGallery = false;
        });
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() {
          _permissionDenied = e.code == 'PERMISSION_DENIED';
          _isLoadingGallery = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingGallery = false);
      }
    }
  }

  void _ensureVideoThumbnail(_GalleryMediaItem item) {
    if (!item.isVideo || _thumbCache.containsKey(item.id) || _loadingThumbs.contains(item.id)) {
      return;
    }
    _loadingThumbs.add(item.id);
    _mediaChannel.invokeMethod<String>('getVideoThumbnail', {
      'id': item.id,
      'path': item.path,
    }).then((thumbPath) {
      _loadingThumbs.remove(item.id);
      if (mounted) {
        setState(() {
          _thumbCache[item.id] = thumbPath;
        });
      }
    }).catchError((_) {
      _loadingThumbs.remove(item.id);
    });
  }

  int _selectionIndexOf(String key) {
    return _selectedItems.indexWhere((e) => e.key == key);
  }

  void _toggleGallerySelection(_GalleryMediaItem item) {
    final idx = _selectionIndexOf(item.key);
    setState(() {
      if (idx != -1) {
        _selectedItems.removeAt(idx);
      } else {
        _selectedItems.add(
          _SelectedMediaEntry(
            key: item.key,
            clip: VideoClip(
              id: const Uuid().v4(),
              path: item.path,
              isRemote: false,
              title: item.title,
              thumbnailUrl: _thumbCache[item.id] ?? (item.isVideo ? '' : item.path),
              durationMs: item.isVideo ? (item.durationMs > 0 ? item.durationMs : 5000) : 3000,
            ),
          ),
        );
      }
    });
  }

  void _toggleMaterialSelection(SampleVideoAsset sample) {
    final key = 'mat_${sample.id}';
    final idx = _selectionIndexOf(key);
    setState(() {
      if (idx != -1) {
        _selectedItems.removeAt(idx);
      } else {
        _selectedItems.add(
          _SelectedMediaEntry(
            key: key,
            clip: VideoClip.fromSample(sample),
          ),
        );
      }
    });
  }

  List<_GalleryMediaItem> get _filteredGalleryItems {
    return _galleryItems.where((item) {
      if (_recentFilterIndex == 0 && !item.isVideo) return false;
      if (_recentFilterIndex == 1 && item.isVideo) return false;
      if (_selectedBucket != 'Recent' && item.bucket != _selectedBucket) return false;
      return true;
    }).toList();
  }

  List<SampleVideoAsset> get _filteredMaterialItems {
    if (_materialFilterIndex == 0) return SampleAssets.stockVideos;
    final cat = _materialCategories[_materialFilterIndex];
    return SampleAssets.stockVideos.where((s) => s.category == cat).toList();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<EditorProvider>();

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // 1. Top Header: X | Recent ▾ | Material | Tune | More
                _buildTopHeader(),

                // 2. Body: Folder List OR Recent Grid OR Material Grid
                Expanded(
                  child: _mainTab == 0
                      ? (_showFolderList ? _buildFolderList() : _buildRecentTab())
                      : _buildMaterialTab(),
                ),
              ],
            ),

            // 3. Bottom Hint Text
            if (!_showFolderList)
              Positioned(
                left: 0,
                right: 0,
                bottom: 18,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.background.withOpacity(0.75),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _selectedItems.isEmpty
                            ? 'You can select video(s) / photo(s)'
                            : '${_selectedItems.length} selected',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // 4. Floating Circular Next (->) Button
            if (!_showFolderList)
              Positioned(
                right: 16,
                bottom: 22,
                child: GestureDetector(
                  onTap: _selectedItems.isEmpty ? null : () => _confirmImport(provider),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: _selectedItems.isEmpty ? Colors.white24 : AppTheme.primary,
                      shape: BoxShape.circle,
                      boxShadow: _selectedItems.isEmpty
                          ? null
                          : [
                              BoxShadow(
                                color: AppTheme.primary.withOpacity(0.45),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                    ),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      color: _selectedItems.isEmpty ? Colors.white54 : Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopHeader() {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(
        color: AppTheme.background,
        border: Border(bottom: BorderSide(color: AppTheme.stroke, width: 0.6)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 22, color: Colors.white70),
            onPressed: () => Navigator.pop(context),
          ),
          const Spacer(),
          // Recent (with folder dropdown)
          GestureDetector(
            onTap: () {
              setState(() {
                if (_mainTab == 0) {
                  _showFolderList = !_showFolderList;
                } else {
                  _mainTab = 0;
                  _showFolderList = false;
                }
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _selectedBucket,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: _mainTab == 0 ? FontWeight.bold : FontWeight.w500,
                      color: _mainTab == 0 ? Colors.white : AppTheme.textMuted,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    _showFolderList ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded,
                    size: 20,
                    color: _mainTab == 0 ? Colors.white : AppTheme.textMuted,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          // Material (App default stock content)
          GestureDetector(
            onTap: () {
              setState(() {
                _mainTab = 1;
                _showFolderList = false;
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Text(
                'Material',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: _mainTab == 1 ? FontWeight.bold : FontWeight.w500,
                  color: _mainTab == 1 ? Colors.white : AppTheme.textMuted,
                ),
              ),
            ),
          ),
          const Spacer(),
          if (!widget.isAddingToCurrentProject)
            IconButton(
              icon: const Icon(Icons.tune_rounded, size: 20, color: Colors.white70),
              tooltip: 'Canvas Ratio (${_selectedRatio.name})',
              onPressed: _showAspectRatioSheet,
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, size: 20, color: Colors.white70),
            color: AppTheme.surfaceElevated,
            onSelected: (value) {
              if (value == 'camera') _captureFromCamera(video: true);
              if (value == 'system') _pickSystemMedia();
              if (value == 'refresh') _loadGalleryMedia();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'camera', child: Text('Record with Camera', style: TextStyle(fontSize: 13))),
              PopupMenuItem(value: 'system', child: Text('System File Picker', style: TextStyle(fontSize: 13))),
              PopupMenuItem(value: 'refresh', child: Text('Refresh Gallery', style: TextStyle(fontSize: 13))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRecentTab() {
    final items = _filteredGalleryItems;

    return Column(
      children: [
        // Sub-tabs: VIDEO | PHOTO | ALL
        Container(
          height: 38,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppTheme.stroke, width: 0.6)),
          ),
          child: Row(
            children: [
              _buildSubTab('VIDEO', 0, _recentFilterIndex, (i) => setState(() => _recentFilterIndex = i)),
              _buildSubTab('PHOTO', 1, _recentFilterIndex, (i) => setState(() => _recentFilterIndex = i)),
              _buildSubTab('ALL', 2, _recentFilterIndex, (i) => setState(() => _recentFilterIndex = i)),
            ],
          ),
        ),

        // Grid / Loading / Permission state
        Expanded(
          child: _isLoadingGallery
              ? const Center(child: CircularProgressIndicator(color: AppTheme.primary, strokeWidth: 2))
              : _permissionDenied
                  ? _buildPermissionPrompt()
                  : items.isEmpty
                      ? _buildEmptyGalleryState()
                      : GridView.builder(
                          padding: const EdgeInsets.only(bottom: 84),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 2,
                            mainAxisSpacing: 2,
                            childAspectRatio: 1.0,
                          ),
                          itemCount: items.length + 1,
                          itemBuilder: (context, index) {
                            if (index == 0) return _buildCameraTile();
                            final item = items[index - 1];
                            if (item.isVideo) _ensureVideoThumbnail(item);
                            return _buildGalleryTile(item);
                          },
                        ),
        ),
      ],
    );
  }

  Widget _buildGalleryTile(_GalleryMediaItem item) {
    final selIdx = _selectionIndexOf(item.key);
    final isSelected = selIdx != -1;
    final thumbPath = item.isVideo ? _thumbCache[item.id] : item.path;

    return GestureDetector(
      onTap: () => _toggleGallerySelection(item),
      child: Container(
        foregroundDecoration: isSelected
            ? BoxDecoration(
                border: Border.all(color: AppTheme.primary, width: 2.5),
              )
            : null,
        color: AppTheme.surfaceCard,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (thumbPath != null && thumbPath.isNotEmpty)
              Image.file(
                File(thumbPath),
                fit: BoxFit.cover,
                cacheWidth: 260,
                errorBuilder: (_, __, ___) => const Center(
                  child: Icon(Icons.broken_image_outlined, color: Colors.white24, size: 22),
                ),
              )
            else
              Center(
                child: Icon(
                  item.isVideo ? Icons.videocam_outlined : Icons.image_outlined,
                  color: Colors.white24,
                  size: 24,
                ),
              ),

            // Subtle bottom gradient for duration legibility
            if (item.isVideo)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 24,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.transparent, Colors.black.withOpacity(0.75)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ),

            // Duration label (bottom-left)
            if (item.isVideo)
              Positioned(
                left: 5,
                bottom: 4,
                child: Text(
                  item.formattedDuration,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),

            // Selection badge (top-right)
            Positioned(
              top: 5,
              right: 5,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: isSelected ? AppTheme.primary : Colors.black38,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white70, width: 1.2),
                ),
                child: isSelected
                    ? Center(
                        child: Text(
                          '${selIdx + 1}',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _cameraActionLabel {
    if (_recentFilterIndex == 1) return 'Take Photo with Camera';
    if (_recentFilterIndex == 2) return 'Open Camera';
    return 'Record Video with Camera';
  }

  void _onCameraTileTap() {
    if (_recentFilterIndex == 1) {
      _captureFromCamera(video: false);
    } else if (_recentFilterIndex == 2) {
      _showCameraSourceSheet();
    } else {
      _captureFromCamera(video: true);
    }
  }

  Widget _buildCameraTile() {
    final isPhotoTab = _recentFilterIndex == 1;
    final isAllTab = _recentFilterIndex == 2;
    return GestureDetector(
      onTap: _onCameraTileTap,
      child: Container(
        color: AppTheme.surfaceCard,
        foregroundDecoration: BoxDecoration(
          border: Border.all(color: AppTheme.primary.withOpacity(0.55), width: 1.2),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  isPhotoTab ? Icons.photo_camera_rounded : Icons.videocam_rounded,
                  size: 30,
                  color: AppTheme.primaryLight,
                ),
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Camera',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            const SizedBox(height: 2),
            Text(
              isPhotoTab
                  ? 'Take Photo'
                  : isAllTab
                      ? 'Video • Photo'
                      : 'Record Video',
              style: const TextStyle(fontSize: 9.5, color: AppTheme.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  void _showCameraSourceSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Record with Camera',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                const SizedBox(height: 6),
                ListTile(
                  leading: const Icon(Icons.videocam_rounded, color: AppTheme.primaryLight),
                  title: const Text('Record Video', style: TextStyle(color: Colors.white, fontSize: 13.5)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _captureFromCamera(video: true);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_camera_rounded, color: AppTheme.primaryLight),
                  title: const Text('Take Photo', style: TextStyle(color: Colors.white, fontSize: 13.5)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _captureFromCamera(video: false);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFolderList() {
    // Group items by bucket
    final Map<String, List<_GalleryMediaItem>> buckets = {'Recent': []};
    for (final item in _galleryItems) {
      if (_recentFilterIndex == 0 && !item.isVideo) continue;
      if (_recentFilterIndex == 1 && item.isVideo) continue;
      buckets['Recent']!.add(item);
      buckets.putIfAbsent(item.bucket, () => []).add(item);
    }

    final folderNames = buckets.keys.toList();

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 6),
      itemCount: folderNames.length,
      itemBuilder: (context, index) {
        final name = folderNames[index];
        final list = buckets[name]!;
        final first = list.isNotEmpty ? list.first : null;
        if (first != null && first.isVideo) _ensureVideoThumbnail(first);
        final thumbPath = first == null ? null : (first.isVideo ? _thumbCache[first.id] : first.path);
        final isSelected = _selectedBucket == name;

        return InkWell(
          onTap: () {
            setState(() {
              _selectedBucket = name;
              _showFolderList = false;
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            color: isSelected ? AppTheme.primary.withOpacity(0.12) : Colors.transparent,
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceCard,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: (thumbPath != null && thumbPath.isNotEmpty)
                      ? Image.file(File(thumbPath), fit: BoxFit.cover, cacheWidth: 150)
                      : const Icon(Icons.folder_outlined, color: Colors.white38, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${list.length} items',
                        style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
                if (isSelected)
                  const Icon(Icons.check_rounded, size: 18, color: AppTheme.primaryLight),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMaterialTab() {
    final items = _filteredMaterialItems;

    return Column(
      children: [
        // Sub-tabs: All | Cinematic | Nature | Lifestyle
        Container(
          height: 38,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppTheme.stroke, width: 0.6)),
          ),
          child: Row(
            children: List.generate(
              _materialCategories.length,
              (i) => _buildSubTab(
                _materialCategories[i],
                i,
                _materialFilterIndex,
                (idx) => setState(() => _materialFilterIndex = idx),
              ),
            ),
          ),
        ),

        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 84),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 4,
              mainAxisSpacing: 4,
              childAspectRatio: 0.85,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final sample = items[index];
              final key = 'mat_${sample.id}';
              final selIdx = _selectionIndexOf(key);
              final isSelected = selIdx != -1;

              return GestureDetector(
                onTap: () => _toggleMaterialSelection(sample),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: AppTheme.surfaceCard,
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected ? AppTheme.primary : AppTheme.stroke,
                      width: isSelected ? 2.5 : 0.8,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImage(imageUrl: sample.thumbnailUrl, fit: BoxFit.cover),
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Colors.transparent, Colors.black.withOpacity(0.8)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 5,
                        right: 5,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: isSelected ? AppTheme.primary : Colors.black45,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white70, width: 1.2),
                          ),
                          child: isSelected
                              ? Center(
                                  child: Text(
                                    '${selIdx + 1}',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                      ),
                      Positioned(
                        left: 5,
                        right: 5,
                        bottom: 4,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              sample.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              sample.durationStr,
                              style: const TextStyle(
                                fontSize: 9,
                                color: AppTheme.cyan,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSubTab(String label, int index, int activeIndex, ValueChanged<int> onTap) {
    final isActive = index == activeIndex;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                color: isActive ? AppTheme.primaryLight : AppTheme.textMuted,
              ),
            ),
            const SizedBox(height: 5),
            Container(
              width: 22,
              height: 2.5,
              decoration: BoxDecoration(
                color: isActive ? AppTheme.primaryLight : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionPrompt() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.photo_library_outlined, size: 42, color: AppTheme.primaryLight),
            const SizedBox(height: 12),
            const Text(
              'Allow Gallery Access',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            const SizedBox(height: 6),
            const Text(
              'Grant storage permission to show your device videos and photos here.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _loadGalleryMedia,
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
              child: const Text('Grant Permission'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _pickSystemMedia,
              child: const Text('Or Open System Picker', style: TextStyle(color: AppTheme.cyan, fontSize: 12)),
            ),
            TextButton(
              onPressed: _onCameraTileTap,
              child: Text(_cameraActionLabel, style: const TextStyle(color: AppTheme.cyan, fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyGalleryState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.perm_media_outlined, size: 38, color: Colors.white24),
          const SizedBox(height: 10),
          const Text(
            'No media found in this folder',
            style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: _pickSystemMedia,
            child: const Text('Pick from System Gallery', style: TextStyle(color: AppTheme.cyan, fontSize: 12)),
          ),
          TextButton(
            onPressed: _onCameraTileTap,
            child: Text(_cameraActionLabel, style: const TextStyle(color: AppTheme.cyan, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  void _showAspectRatioSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Canvas Aspect Ratio',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: AspectRatioPreset.values.map((preset) {
                    final isSelected = preset == _selectedRatio;
                    return ChoiceChip(
                      showCheckmark: false,
                      label: Text('${preset.name} (${preset.subtitle.split(' ').first})'),
                      selected: isSelected,
                      selectedColor: AppTheme.primary,
                      backgroundColor: AppTheme.surfaceCard,
                      labelStyle: TextStyle(
                        fontSize: 11.5,
                        color: isSelected ? Colors.white : AppTheme.textSecondary,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      ),
                      onSelected: (_) {
                        setState(() => _selectedRatio = preset);
                        Navigator.pop(ctx);
                      },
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

  Future<void> _confirmImport(EditorProvider provider) async {
    final clips = _selectedItems.map((e) => e.clip).toList();
    if (clips.isEmpty) return;

    if (widget.isAddingToCurrentProject) {
      provider.addClips(clips);
      Navigator.pop(context);
    } else {
      await provider.createNewProject(
        name: clips.first.title,
        ratio: _selectedRatio,
        initialClips: clips,
      );
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const EditorScreen()),
        );
      }
    }
  }

  Future<void> _pickSystemMedia() async {
    try {
      final XFile? file = await _picker.pickMedia();
      if (file != null && mounted) {
        final lower = file.path.toLowerCase();
        final isImage = lower.endsWith('.jpg') ||
            lower.endsWith('.jpeg') ||
            lower.endsWith('.png') ||
            lower.endsWith('.webp') ||
            lower.endsWith('.heic');
        final clip = VideoClip(
          id: const Uuid().v4(),
          path: file.path,
          isRemote: false,
          title: file.name,
          thumbnailUrl: isImage ? file.path : '',
          durationMs: isImage ? 3000 : 10000,
        );
        final provider = context.read<EditorProvider>();
        if (widget.isAddingToCurrentProject) {
          provider.addClips([clip]);
          Navigator.pop(context);
        } else {
          await provider.createNewProject(
            name: clip.title,
            ratio: _selectedRatio,
            initialClips: [clip],
          );
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const EditorScreen()),
            );
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _captureFromCamera({required bool video}) async {
    try {
      final XFile? file = video
          ? await _picker.pickVideo(source: ImageSource.camera)
          : await _picker.pickImage(source: ImageSource.camera);
      if (file == null || !mounted) return;
      final clip = VideoClip(
        id: const Uuid().v4(),
        path: file.path,
        isRemote: false,
        title: video ? 'Camera Recording' : 'Camera Photo',
        thumbnailUrl: video ? '' : file.path,
        durationMs: video ? 10000 : 3000,
      );
      final provider = context.read<EditorProvider>();
      if (widget.isAddingToCurrentProject) {
        provider.addClips([clip]);
        Navigator.pop(context);
      } else {
        await provider.createNewProject(
          name: 'Camera Project',
          ratio: _selectedRatio,
          initialClips: [clip],
        );
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const EditorScreen()),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not open camera')));
      }
    }
  }
}
