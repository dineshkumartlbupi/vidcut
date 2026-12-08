import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import '../state/editor_provider.dart';
import '../models/audio_track.dart';
import '../core/sample_assets.dart';
import '../core/theme.dart';

class AudioPickerSheet extends StatefulWidget {
  final EditorProvider provider;

  const AudioPickerSheet({super.key, required this.provider});

  @override
  State<AudioPickerSheet> createState() => _AudioPickerSheetState();
}

class _AudioPickerSheetState extends State<AudioPickerSheet> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clip = widget.provider.selectedClip;
    final isMuted = clip?.isMuted ?? false;
    final videoVolume = clip?.volume ?? 1.0;

    final maxSheetHeight = (MediaQuery.of(context).size.height * 0.40).clamp(250.0, 340.0);

    return Container(
      height: maxSheetHeight,
      decoration: const BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        border: Border(top: BorderSide(color: AppTheme.stroke)),
      ),
      child: Column(
        children: [
          // Drag handle + Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 2),
            child: Column(
              children: [
                Container(
                  width: 34,
                  height: 3.5,
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.library_music_rounded, color: AppTheme.cyan, size: 17),
                        SizedBox(width: 7),
                        Text(
                          'Audio & Music',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => widget.provider.setActiveTool('none'),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Original Video Audio Mixing Bar
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: AppTheme.surfaceCard,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.stroke),
            ),
            child: Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    widget.provider.updateClipVolume(
                      widget.provider.selectedClipIndex,
                      videoVolume,
                      !isMuted,
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                      color: isMuted ? AppTheme.redPlayhead : AppTheme.cyan,
                      size: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Original',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.white),
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                    ),
                    child: Slider(
                      value: isMuted ? 0.0 : videoVolume.clamp(0.0, 2.0),
                      min: 0.0,
                      max: 2.0,
                      divisions: 20,
                      onChanged: (val) {
                        widget.provider.updateClipVolume(
                          widget.provider.selectedClipIndex,
                          val,
                          val == 0.0,
                        );
                      },
                    ),
                  ),
                ),
                SizedBox(
                  width: 38,
                  child: Text(
                    isMuted ? 'Muted' : '${(videoVolume * 100).toInt()}%',
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontSize: 11, color: AppTheme.cyan, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),

          // Tabs
          SizedBox(
            height: 34,
            child: TabBar(
              controller: _tabController,
              indicatorColor: AppTheme.primary,
              indicatorWeight: 2.5,
              labelColor: Colors.white,
              unselectedLabelColor: AppTheme.textMuted,
              labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              unselectedLabelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
              tabs: const [
                Tab(text: 'Royalty-Free Tracks'),
                Tab(text: 'Sound Effects (SFX)'),
              ],
            ),
          ),

          // Tab views
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // 1. Music Tracks
                _buildMusicList(),

                // 2. Sound Effects
                _buildSfxList(),
              ],
            ),
          ),

          // Action Buttons: Extract Audio & Import Custom Audio
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.cyan,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                      ),
                      onPressed: _extractAudioFromGalleryVideo,
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.music_video_rounded, size: 15),
                            SizedBox(width: 5),
                            Text('Extract from Video', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppTheme.primary, width: 1.2),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                      ),
                      onPressed: _pickCustomAudio,
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.file_upload_outlined, size: 15, color: AppTheme.primaryLight),
                            SizedBox(width: 5),
                            Text('Import MP3', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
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

  Widget _buildMusicList() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      itemCount: SampleAssets.musicTracks.length,
      itemBuilder: (context, index) {
        final track = SampleAssets.musicTracks[index];

        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: AppTheme.surfaceCard,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.strokeLight, width: 0.8),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.music_note, color: AppTheme.primaryLight, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Colors.white),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${track.artist} • ${track.category} • ${track.durationStr}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5, color: AppTheme.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 28,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: const Size(52, 28),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                  ),
                  onPressed: () {
                    widget.provider.addAudioTrack(
                      AudioTrack(
                        id: const Uuid().v4(),
                        title: track.title,
                        artist: track.artist,
                        audioUrl: track.audioUrl,
                        durationMs: (track.durationSeconds * 1000).toInt(),
                        startOnTimelineMs: widget.provider.currentTimeMs,
                      ),
                    );
                    widget.provider.setActiveTool('none');
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Added "${track.title}" to audio track'),
                        backgroundColor: AppTheme.emeraldGreen,
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  },
                  child: const Text('Add', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSfxList() {
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 2.5,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: SampleAssets.soundEffects.length,
      itemBuilder: (context, index) {
        final sfx = SampleAssets.soundEffects[index];

        return InkWell(
          onTap: () {
            widget.provider.addAudioTrack(
              AudioTrack(
                id: const Uuid().v4(),
                title: sfx.title,
                audioUrl: sfx.audioUrl,
                durationMs: 1500,
                startOnTimelineMs: widget.provider.currentTimeMs,
                isSfx: true,
              ),
            );
            widget.provider.setActiveTool('none');
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Added SFX "${sfx.title}" at ${widget.provider.currentTimeMs ~/ 1000}s'),
                backgroundColor: AppTheme.cyan,
                duration: const Duration(seconds: 1),
              ),
            );
          },
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.surfaceCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.stroke),
            ),
            child: Row(
              children: [
                Text(sfx.icon, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        sfx.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.white),
                      ),
                      Text(
                        sfx.durationStr,
                        style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.add_circle_outline, size: 16, color: AppTheme.primaryLight),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickCustomAudio() async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.audio);
      if (files.isNotEmpty && files.first.path != null) {
        final path = files.first.path!;
        final name = files.first.name;
        widget.provider.addAudioTrack(
          AudioTrack(
            id: const Uuid().v4(),
            title: name,
            artist: 'Imported Audio',
            audioUrl: path,
            durationMs: 30000,
            startOnTimelineMs: widget.provider.currentTimeMs,
          ),
        );
        widget.provider.setActiveTool('none');
      }
    } catch (_) {}
  }

  Future<void> _extractAudioFromGalleryVideo() async {
    try {
      final ImagePicker picker = ImagePicker();
      final XFile? video = await picker.pickVideo(source: ImageSource.gallery);
      if (video != null && mounted) {
        final success = await widget.provider.extractAndAddAudioFromVideo(
          video.path,
          'Extracted: ${video.name}',
        );
        if (mounted) {
          if (success) {
            widget.provider.setActiveTool('none');
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Extracted high-quality audio from "${video.name}"!'),
                backgroundColor: AppTheme.emeraldGreen,
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('No audio track found in selected video.'),
                backgroundColor: AppTheme.redPlayhead,
              ),
            );
          }
        }
      }
    } catch (e) {
      debugPrint('Error picking video for audio extraction: $e');
    }
  }
}
