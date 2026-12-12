import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:image_picker/image_picker.dart';

import '../state/editor_provider.dart';
import '../models/sticker_layer.dart';
import '../core/theme.dart';
import '../core/sample_assets.dart';
import '../widgets/video_player_viewport.dart';
import '../widgets/timeline_view.dart';
import '../widgets/filter_selector.dart';
import '../widgets/audio_picker_sheet.dart';
import '../widgets/speed_selector_sheet.dart';
import '../widgets/canvas_ratio_sheet.dart';
import '../screens/text_add_screen.dart';
import '../widgets/transition_selector_sheet.dart';
import 'media_picker_screen.dart';
import 'export_screen.dart';

class EditorScreen extends StatelessWidget {
  const EditorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<EditorProvider>();
    final project = provider.currentProject;

    if (project == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Editor')),
        body: const Center(child: Text('No project selected')),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            // 1. Video Preview Area with Floating Top Controls (YouCut layout, VidCut dark theme)
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(44, 6, 44, 6),
                      child: VideoPlayerViewport(provider: provider),
                    ),
                  ),
                  // Top-left Back & Help buttons
                  Positioned(
                    top: 8,
                    left: 10,
                    child: Row(
                      children: [
                        _buildCircleHeaderBtn(
                          icon: Icons.arrow_back_rounded,
                          onTap: () {
                            provider.pause();
                            provider.saveCurrentProject();
                            Navigator.pop(context);
                          },
                        ),
                        const SizedBox(width: 6),
                        _buildCircleHeaderBtn(
                          icon: Icons.help_outline_rounded,
                          onTap: () => _showTipsDialog(context),
                        ),
                      ],
                    ),
                  ),
                  // Top-right Export / Save button
                  Positioned(
                    top: 8,
                    right: 10,
                    child: SizedBox(
                      height: 32,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                          elevation: 0,
                        ),
                        onPressed: () {
                          provider.pause();
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ExportScreen(),
                            ),
                          );
                        },
                        child: const Text(
                          'EXPORT',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 2. Transport Bar (Undo, Redo, |<, Play/Pause, Aspect Ratio)
            _buildTransportBar(context, provider),

            // 3. Active Tool Panel OR Tool Bar + Center-Playhead Timeline
            if (provider.activeTool != 'none') ...[
              TimelineView(
                provider: provider,
                onAddClip: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const MediaPickerScreen(
                        isAddingToCurrentProject: true,
                      ),
                    ),
                  );
                },
              ),
              _buildActiveToolDrawer(context, provider),
            ] else ...[
              _buildEditingToolbar(context, provider),
              TimelineView(
                provider: provider,
                onAddClip: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const MediaPickerScreen(
                        isAddingToCurrentProject: true,
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCircleHeaderBtn({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard.withOpacity(0.85),
          shape: BoxShape.circle,
          border: Border.all(color: AppTheme.stroke),
        ),
        child: Icon(icon, size: 17, color: Colors.white),
      ),
    );
  }

  Widget _buildTransportBar(BuildContext context, EditorProvider provider) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: AppTheme.background,
        border: Border(top: BorderSide(color: AppTheme.stroke, width: 0.6)),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Left: Undo & Redo
          Align(
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(
                    Icons.undo_rounded,
                    size: 18,
                    color: provider.canUndo ? Colors.white : Colors.white24,
                  ),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: provider.canUndo ? () => provider.undo() : null,
                ),
                IconButton(
                  icon: Icon(
                    Icons.redo_rounded,
                    size: 18,
                    color: provider.canRedo ? Colors.white : Colors.white24,
                  ),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: provider.canRedo ? () => provider.redo() : null,
                ),
              ],
            ),
          ),

          // Dead-Center: Seek Start + Play/Pause
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(
                  Icons.skip_previous_rounded,
                  size: 20,
                  color: Colors.white70,
                ),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: () => provider.seekTo(0),
              ),
              const SizedBox(width: 4),
              IconButton(
                icon: Icon(
                  provider.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 28,
                  color: Colors.white,
                ),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 38, minHeight: 34),
                onPressed: provider.togglePlay,
              ),
            ],
          ),

          // Right: Keyframe Diamond (when Text/PIP active) + Canvas Ratio
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (provider.canKeyframeActiveLayer) ...[
                  ValueListenableBuilder<int>(
                    valueListenable: provider.playheadNotifier,
                    builder: (context, _, __) {
                      final hasKf = provider.hasKeyframeAtPlayhead;
                      return GestureDetector(
                        onTap: provider.toggleKeyframeAtPlayhead,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: hasKf
                                ? AppTheme.amberHandle.withOpacity(0.2)
                                : AppTheme.surfaceCard,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: hasKf
                                  ? AppTheme.amberHandle
                                  : AppTheme.stroke,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                hasKf
                                    ? Icons.diamond_rounded
                                    : Icons.diamond_outlined,
                                size: 15,
                                color: hasKf
                                    ? AppTheme.amberHandle
                                    : Colors.white,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                hasKf ? '-Key' : '+Key',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: hasKf
                                      ? AppTheme.amberHandle
                                      : Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
                GestureDetector(
                  onTap: () => provider.setActiveTool('canvas'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: Icon(
                      provider.currentProject?.aspectRatio.icon ??
                          Icons.crop_free_rounded,
                      size: 18,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _deleteSelected(EditorProvider provider) {
    final key = provider.activeLayerKey;
    if (key != null && key.startsWith('audio_')) {
      provider.removeAudioTrack(key.substring(6));
    } else if (key != null && key.startsWith('text_')) {
      provider.removeTextLayer(key.substring(5));
    } else if (key != null && key.startsWith('sticker_')) {
      provider.removeStickerLayer(key.substring(8));
    } else {
      provider.removeClip(provider.selectedClipIndex);
    }
  }

  Widget _buildActiveToolDrawer(BuildContext context, EditorProvider provider) {
    switch (provider.activeTool) {
      case 'filters':
        return FilterSelectorSheet(provider: provider);
      case 'music':
        return AudioPickerSheet(provider: provider);
      case 'speed':
        return SpeedSelectorSheet(provider: provider);
      case 'canvas':
        return CanvasRatioSheet(provider: provider);
      case 'stickers':
        return _buildStickersDrawer(context, provider);
      case 'transition':
        return TransitionSelectorSheet(provider: provider);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildEditingToolbar(BuildContext context, EditorProvider provider) {
    final isMuted = provider.isActiveItemMuted;
    final tools = [
      {'id': 'canvas', 'name': 'Canvas', 'icon': Icons.aspect_ratio_rounded},
      {'id': 'speed', 'name': 'Speed', 'icon': Icons.speed_rounded},
      {
        'id': 'transition',
        'name': 'Transitions',
        'icon': Icons.auto_awesome_motion_rounded,
      },
      {'id': 'split', 'name': 'Split', 'icon': Icons.content_cut_rounded},
      {'id': 'filters', 'name': 'Filters', 'icon': Icons.auto_fix_high_rounded},
      {'id': 'delete', 'name': 'Delete', 'icon': Icons.delete_outline_rounded},
      {'id': 'music', 'name': 'Audio', 'icon': Icons.audiotrack_rounded},
      {'id': 'text', 'name': 'Text', 'icon': Icons.title_rounded},
      {
        'id': 'pip',
        'name': 'PIP',
        'icon': Icons.picture_in_picture_alt_rounded,
      },
      {'id': 'stickers', 'name': 'Stickers', 'icon': Icons.layers_rounded},
      {
        'id': 'mute',
        'name': isMuted ? 'Unmute' : 'Mute',
        'icon': isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
      },
      {'id': 'reverse', 'name': 'Reverse', 'icon': Icons.replay_rounded},
      {'id': 'rotate', 'name': 'Rotate', 'icon': Icons.rotate_right_rounded},
      {'id': 'flip', 'name': 'Flip', 'icon': Icons.flip_rounded},
    ];

    return Container(
      height: 54,
      decoration: const BoxDecoration(
        color: AppTheme.background,
        border: Border(top: BorderSide(color: AppTheme.stroke, width: 0.6)),
      ),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        itemCount: tools.length,
        itemBuilder: (context, index) {
          final tool = tools[index];
          final toolId = tool['id'] as String;
          final isSelected = provider.activeTool == toolId;

          return GestureDetector(
            onTap: () {
              if (toolId == 'mute') {
                provider.toggleMuteActiveItem();
              } else if (toolId == 'pip') {
                _pickAndAddStickerImage(context, provider);
              } else if (toolId == 'split') {
                provider.splitActiveLayerAtPlayhead();
              } else if (toolId == 'delete') {
                final canDelete =
                    provider.activeLayerKey != null ||
                    provider.selectedAudioTrack != null ||
                    provider.selectedClipIndex > 0;
                if (canDelete) {
                  _deleteSelected(provider);
                }
              } else if (toolId == 'text') {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TextAddScreen(provider: provider),
                  ),
                );
              } else if (toolId == 'rotate') {
                provider.rotateClip(provider.selectedClipIndex);
              } else if (toolId == 'flip') {
                provider.flipClip(provider.selectedClipIndex);
              } else if (toolId == 'reverse') {
                provider.reverseClip(provider.selectedClipIndex);
              } else {
                provider.setActiveTool(isSelected ? 'none' : toolId);
              }
            },
            child: Container(
              width: 58,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppTheme.primary.withOpacity(0.18)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    tool['icon'] as IconData,
                    size: 19,
                    color: (toolId == 'mute' && isMuted)
                        ? AppTheme.pinkNeon
                        : (isSelected ? AppTheme.primaryLight : Colors.white),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    tool['name'] as String,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.w500,
                      color: (toolId == 'mute' && isMuted)
                          ? AppTheme.pinkNeon
                          : (isSelected
                                ? Colors.white
                                : AppTheme.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildStickersDrawer(BuildContext context, EditorProvider provider) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      color: AppTheme.surfaceElevated,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.layers_rounded, size: 20, color: AppTheme.cyan),
                    SizedBox(width: 8),
                    Text(
                      'Stickers & Photo Overlays (PIP)',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(
                    Icons.close,
                    size: 20,
                    color: Colors.white70,
                  ),
                  onPressed: () => provider.setActiveTool('none'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                // Add Photo Overlay Button (PIP)
                GestureDetector(
                  onTap: () => _pickAndAddStickerImage(context, provider),
                  child: Container(
                    margin: const EdgeInsets.only(right: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: AppTheme.accentGradient,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.pinkNeon.withOpacity(0.4),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                        SizedBox(width: 6),
                        Text(
                          '+ Photo Overlay',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Creator Badges & Stickers
                ...SampleAssets.stickerBadges.map((badge) {
                  return GestureDetector(
                    onTap: () {
                      provider.addStickerLayer(
                        StickerLayer(
                          id: const Uuid().v4(),
                          content: badge,
                          xPercent: 0.5,
                          yPercent: 0.25,
                          startOnTimelineMs: provider.currentTimeMs,
                        ),
                      );
                      provider.setActiveTool('none');
                    },
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceCard,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.stroke),
                      ),
                      child: Center(
                        child: Text(
                          badge,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndAddStickerImage(
    BuildContext context,
    EditorProvider provider,
  ) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Add PIP Overlay',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.photo_library_rounded, size: 18),
                      label: const Text(
                        'Photo PIP',
                        style: TextStyle(fontSize: 13),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => Navigator.pop(ctx, 'photo'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.videocam_rounded, size: 18),
                      label: const Text(
                        'Video PIP',
                        style: TextStyle(fontSize: 13),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.cyan,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => Navigator.pop(ctx, 'video'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (choice == null) return;

    try {
      final ImagePicker picker = ImagePicker();
      final XFile? file = choice == 'video'
          ? await picker.pickVideo(source: ImageSource.gallery)
          : await picker.pickImage(source: ImageSource.gallery);
      if (file != null) {
        provider.addStickerLayer(
          StickerLayer(
            id: const Uuid().v4(),
            content: file.path,
            xPercent: 0.35,
            yPercent: 0.25,
            scale: 1.0,
            startOnTimelineMs: provider.currentTimeMs,
            durationMs: 5000,
          ),
        );
        provider.setActiveTool('none');
      }
    } catch (e) {
      debugPrint('Error picking PIP media: $e');
    }
  }

  void _showRenameDialog(BuildContext context, EditorProvider provider) {
    final controller = TextEditingController(
      text: provider.currentProject?.name,
    );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceElevated,
        title: const Text(
          'Rename Project',
          style: TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Project title...',
            hintStyle: TextStyle(color: AppTheme.textMuted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppTheme.textMuted),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                provider.currentProject?.name = controller.text.trim();
                provider.saveCurrentProject();
              }
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showTipsDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.lightbulb_rounded,
                  color: AppTheme.cyan,
                  size: 22,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Quick Editing Tips (Zero Effort!)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.close,
                    size: 20,
                    color: Colors.white70,
                  ),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _tipRow(
              '✂️ Cut & Split',
              'Drag the red playhead to any frame, then tap "Split Here" on the timeline.',
            ),
            const SizedBox(height: 10),
            _tipRow(
              '◀ Drag to Trim ▶',
              'Tap any clip in the timeline and drag the yellow handles on its edges to shorten it.',
            ),
            const SizedBox(height: 10),
            _tipRow(
              '🎵 Add Music & SFX',
              'Tap the empty audio track or the "Audio" button to add trending beats or funny sounds.',
            ),
            const SizedBox(height: 10),
            _tipRow(
              '💬 Add Viral Text',
              'Tap "Text" to add styled viral hooks and subtitles with 1 tap.',
            ),
            const SizedBox(height: 10),
            _tipRow(
              '↩️ Undo Any Mistake',
              'Made a mistake? Tap the ↩️ button on the timeline to revert instantly!',
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Got it! Start Creating ✨'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tipRow(String title, String desc) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 6,
          height: 6,
          margin: const EdgeInsets.only(top: 6, right: 10),
          decoration: const BoxDecoration(
            color: AppTheme.primaryLight,
            shape: BoxShape.circle,
          ),
        ),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppTheme.textSecondary,
              ),
              children: [
                TextSpan(
                  text: '$title: ',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                TextSpan(text: desc),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
