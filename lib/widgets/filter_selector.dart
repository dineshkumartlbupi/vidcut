import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/filter_preset.dart';
import '../state/editor_provider.dart';
import '../core/theme.dart';

class FilterSelectorSheet extends StatefulWidget {
  final EditorProvider provider;

  const FilterSelectorSheet({super.key, required this.provider});

  @override
  State<FilterSelectorSheet> createState() => _FilterSelectorSheetState();
}

class _FilterSelectorSheetState extends State<FilterSelectorSheet> {
  static const MethodChannel _mediaChannel = MethodChannel('com.vidcut.videoeditor/media_engine');
  final Map<String, String?> _localVideoThumbs = {};

  void _ensureLocalThumb(String videoPath) {
    if (_localVideoThumbs.containsKey(videoPath)) return;
    _localVideoThumbs[videoPath] = null;
    _mediaChannel.invokeMethod<String>('getVideoThumbnail', {
      'id': videoPath.hashCode.abs(),
      'path': videoPath,
    }).then((thumb) {
      if (mounted && thumb != null && thumb.isNotEmpty) {
        setState(() {
          _localVideoThumbs[videoPath] = thumb;
        });
      }
    }).catchError((_) {});
  }

  Widget _buildClipPreviewThumb(dynamic clip, Color fallbackColor) {
    if (clip == null) {
      return Container(color: fallbackColor);
    }
    if (clip.isRemote && (clip.thumbnailUrl as String).isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: clip.thumbnailUrl,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => Container(color: fallbackColor),
      );
    }
    if (clip.isImage) {
      return Image.file(
        File(clip.path),
        fit: BoxFit.cover,
        cacheWidth: 160,
        errorBuilder: (_, __, ___) => Container(color: fallbackColor),
      );
    }
    if ((clip.thumbnailUrl as String).isNotEmpty && File(clip.thumbnailUrl).existsSync()) {
      return Image.file(
        File(clip.thumbnailUrl),
        fit: BoxFit.cover,
        cacheWidth: 160,
        errorBuilder: (_, __, ___) => Container(color: fallbackColor),
      );
    }
    _ensureLocalThumb(clip.path);
    final cached = _localVideoThumbs[clip.path];
    if (cached != null && cached.isNotEmpty) {
      return Image.file(
        File(cached),
        fit: BoxFit.cover,
        cacheWidth: 160,
        errorBuilder: (_, __, ___) => Container(color: fallbackColor),
      );
    }
    return Container(color: fallbackColor);
  }

  @override
  Widget build(BuildContext context) {
    final clip = widget.provider.selectedClip;
    final activeFilterId = clip?.filterId ?? 'none';

    return Container(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        border: Border(top: BorderSide(color: AppTheme.stroke)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.auto_fix_high, size: 17, color: AppTheme.cyan),
                    SizedBox(width: 7),
                    Text(
                      'Filters & LUTs',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20, color: Colors.white70),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => widget.provider.setActiveTool('none'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 82,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: FilterPreset.all.length,
              itemBuilder: (context, index) {
                final filter = FilterPreset.all[index];
                final isSelected = filter.id == activeFilterId;

                return GestureDetector(
                  onTap: () {
                    widget.provider.setClipFilter(widget.provider.selectedClipIndex, filter.id);
                  },
                  child: Container(
                    width: 64,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          foregroundDecoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSelected ? AppTheme.primaryLight : Colors.white24,
                              width: isSelected ? 2.2 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ColorFiltered(
                                colorFilter: ColorFilter.matrix(filter.matrix),
                                child: _buildClipPreviewThumb(clip, filter.previewColor),
                              ),
                              if (isSelected)
                                Container(
                                  color: Colors.black26,
                                  child: const Center(
                                    child: Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          filter.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                            color: isSelected ? Colors.white : AppTheme.textSecondary,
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
      ),
    );
  }
}
