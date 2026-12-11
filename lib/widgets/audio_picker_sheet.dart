import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import '../core/sample_assets.dart';
import '../core/theme.dart';
import '../models/audio_track.dart';
import '../state/editor_provider.dart';

class AudioPickerSheet extends StatefulWidget {
  final EditorProvider provider;
  const AudioPickerSheet({super.key, required this.provider});

  @override
  State<AudioPickerSheet> createState() => _AudioPickerSheetState();
}

class _DeviceAudioItem {
  final String id;
  final String path;
  final String title;
  final String artist;
  final int durationMs;

  const _DeviceAudioItem({
    required this.id,
    required this.path,
    required this.title,
    required this.artist,
    required this.durationMs,
  });

  String get durationStr {
    final totalSec = (durationMs / 1000).round();
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

class _AudioPickerSheetState extends State<AudioPickerSheet>
    with SingleTickerProviderStateMixin {
  static const MethodChannel _mediaChannel = MethodChannel('com.vidcut.videoeditor/media_engine');
  late final TabController _tabs;
  final _search = TextEditingController();
  String _query = '';
  bool _isLoadingAudio = true;
  bool _permissionDenied = false;
  List<_DeviceAudioItem> _deviceTracks = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _search.addListener(
      () => setState(() => _query = _search.text.toLowerCase()),
    );
    _loadDeviceAudio();
  }

  Future<void> _loadDeviceAudio() async {
    setState(() {
      _isLoadingAudio = true;
      _permissionDenied = false;
    });
    try {
      final List<dynamic>? raw = await _mediaChannel.invokeMethod<List<dynamic>>('getDeviceAudio');
      final list = <_DeviceAudioItem>[];
      if (raw != null) {
        for (final entry in raw) {
          final map = Map<String, dynamic>.from(entry as Map);
          list.add(
            _DeviceAudioItem(
              id: map['id']?.toString() ?? const Uuid().v4(),
              path: map['path'] as String? ?? '',
              title: map['title'] as String? ?? 'Audio',
              artist: map['artist'] as String? ?? 'Unknown Artist',
              durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
            ),
          );
        }
      }
      if (mounted) {
        setState(() {
          _deviceTracks = list;
          _isLoadingAudio = false;
        });
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() {
          _permissionDenied = e.code == 'PERMISSION_DENIED';
          _isLoadingAudio = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingAudio = false);
      }
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = (MediaQuery.of(context).size.height * .48).clamp(
      350.0,
      520.0,
    );
    return Container(
      height: height,
      decoration: const BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        border: Border(top: BorderSide(color: AppTheme.stroke)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 4),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => widget.provider.setActiveTool('none'),
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                const Text(
                  'Music',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => widget.provider.setActiveTool('none'),
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: TextField(
              controller: _search,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Search',
                hintStyle: const TextStyle(color: AppTheme.textMuted),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppTheme.textMuted,
                  size: 20,
                ),
                filled: true,
                fillColor: AppTheme.surfaceCard,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          SizedBox(
            height: 42,
            child: TabBar(
              controller: _tabs,
              indicatorColor: AppTheme.primary,
              indicatorWeight: 3,
              labelColor: AppTheme.primaryLight,
              unselectedLabelColor: AppTheme.textSecondary,
              tabs: const [
                Tab(text: 'MY MUSIC'),
                Tab(text: 'FEATURED'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [_myMusic(), _featured()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _featured() {
    final tracks = SampleAssets.musicTracks
        .where(
          (t) =>
              t.title.toLowerCase().contains(_query) ||
              t.artist.toLowerCase().contains(_query),
        )
        .toList();
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      itemCount: tracks.length,
      itemBuilder: (_, i) {
        final track = tracks[i];
        return _row(
          title: track.title,
          subtitle: '${track.artist}  •  ${track.durationStr}',
          trailing: IconButton(
            onPressed: () => _addFeatured(track),
            icon: const Icon(
              Icons.add_circle_outline_rounded,
              color: AppTheme.primaryLight,
            ),
            visualDensity: VisualDensity.compact,
          ),
        );
      },
    );
  }

  Widget _myMusic() {
    final tracks = _deviceTracks
        .where(
          (t) =>
              t.title.toLowerCase().contains(_query) ||
              t.artist.toLowerCase().contains(_query),
        )
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: SizedBox(
            width: double.infinity,
            height: 34,
            child: OutlinedButton.icon(
              onPressed: _extractAudioFromGalleryVideo,
              icon: const Icon(Icons.headphones_rounded, size: 15, color: AppTheme.cyan),
              label: const Text('Extract Audio from Video', style: TextStyle(fontSize: 11.5)),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: AppTheme.stroke),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ),
        ),
        Expanded(
          child: _isLoadingAudio
              ? const Center(child: CircularProgressIndicator(color: AppTheme.primary, strokeWidth: 2))
              : _permissionDenied
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Allow audio permission to see your music',
                            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: _loadDeviceAudio,
                            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
                            child: const Text('Grant Permission', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    )
                  : tracks.isEmpty
                      ? const Center(
                          child: Text(
                            'No audio files found on device',
                            style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                          itemCount: tracks.length,
                          itemBuilder: (_, i) {
                            final track = tracks[i];
                            return _row(
                              title: track.title,
                              subtitle: '${track.artist}  •  ${track.durationStr}',
                              trailing: IconButton(
                                onPressed: () => _addDeviceAudio(track),
                                icon: const Icon(
                                  Icons.add_circle_outline_rounded,
                                  color: AppTheme.primaryLight,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }

  Widget _row({
    required String title,
    required String subtitle,
    required Widget trailing,
  }) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: AppTheme.surfaceCard,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AppTheme.stroke),
    ),
    child: Row(
      children: [
        const CircleAvatar(
          radius: 19,
          backgroundColor: Color(0x332E8BFF),
          child: Icon(
            Icons.music_note_rounded,
            color: AppTheme.primaryLight,
            size: 20,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ),
        trailing,
      ],
    ),
  );

  void _addFeatured(dynamic track) {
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
  }

  void _addDeviceAudio(_DeviceAudioItem track) {
    widget.provider.addAudioTrack(
      AudioTrack(
        id: const Uuid().v4(),
        title: track.title,
        artist: track.artist,
        audioUrl: track.path,
        durationMs: track.durationMs > 0 ? track.durationMs : 30000,
        startOnTimelineMs: widget.provider.currentTimeMs,
      ),
    );
    widget.provider.setActiveTool('none');
  }

  Future<void> _extractAudioFromGalleryVideo() async {
    final video = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (video == null || !mounted) return;
    if (await widget.provider.extractAndAddAudioFromVideo(
          video.path,
          'Extracted: ${video.name}',
        ) &&
        mounted) {
      widget.provider.setActiveTool('none');
    }
  }
}
