import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:uuid/uuid.dart';

import '../models/project.dart';
import '../models/video_clip.dart';
import '../models/audio_track.dart';
import '../models/text_layer.dart';
import '../models/sticker_layer.dart';
import '../models/keyframe.dart';
import '../core/constants.dart';
import '../services/project_storage_service.dart';

class EditorProvider extends ChangeNotifier {
  List<VideoProject> _projects = [];
  VideoProject? _currentProject;
  int _selectedClipIndex = 0;
  String? _selectedAudioTrackId;
  String? _activeLayerKey;
  int _currentTimeMs = 0;
  final ValueNotifier<int> playheadNotifier = ValueNotifier<int>(0);
  bool _isPlaying = false;
  String _activeTool =
      'none'; // 'none', 'trim', 'canvas', 'speed', 'filters', 'adjust', 'music', 'text', 'stickers', 'transition'

  VideoPlayerController? _videoController;
  final AudioPlayer _audioPlayer = AudioPlayer();
  Timer? _playbackTicker;
  bool _isSeekingVideo = false;
  int? _pendingSeekMs;

  // Undo / Redo history stacks (Zero-fear editing)
  final List<String> _undoStack = [];
  final List<String> _redoStack = [];

  // Getters
  List<VideoProject> get projects => _projects;
  VideoProject? get currentProject => _currentProject;
  int get selectedClipIndex => _selectedClipIndex;
  String? get selectedAudioTrackId => _selectedAudioTrackId;
  String? get activeLayerKey => _activeLayerKey;
  int get currentTimeMs => _currentTimeMs;

  AudioTrack? get selectedAudioTrack {
    if (_currentProject == null || _selectedAudioTrackId == null) return null;
    for (final t in _currentProject!.audioTracks) {
      if (t.id == _selectedAudioTrackId) return t;
    }
    return null;
  }

  bool get isPlaying => _isPlaying;
  String get activeTool => _activeTool;
  VideoPlayerController? get videoController => _videoController;
  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  VideoClip? get selectedClip {
    if (_currentProject == null || _currentProject!.clips.isEmpty) return null;
    if (_selectedClipIndex >= 0 &&
        _selectedClipIndex < _currentProject!.clips.length) {
      return _currentProject!.clips[_selectedClipIndex];
    }
    return _currentProject!.clips.first;
  }

  EditorProvider() {
    loadProjects();
  }

  Future<void> loadProjects() async {
    _projects = await ProjectStorageService.loadAllProjects();
    notifyListeners();
  }

  void setActiveTool(String tool) {
    _activeTool = tool;
    notifyListeners();
  }

  Future<void> openProject(VideoProject project) async {
    _currentProject = project;
    _selectedClipIndex = 0;
    _currentTimeMs = 0;
    playheadNotifier.value = 0;
    _isPlaying = false;
    _activeTool = 'none';

    await _initVideoForCurrentClip();
    notifyListeners();
  }

  Future<void> createNewProject({
    String name = 'New Edit',
    AspectRatioPreset ratio = AspectRatioPreset.ratio9_16,
    List<VideoClip>? initialClips,
  }) async {
    final newProj = VideoProject(
      id: const Uuid().v4(),
      name: name,
      aspectRatio: ratio,
      clips: initialClips ?? [],
    );

    _projects.insert(0, newProj);
    await ProjectStorageService.saveProject(newProj);
    await openProject(newProj);
  }

  Future<void> deleteProject(String id) async {
    await ProjectStorageService.deleteProject(id);
    _projects.removeWhere((p) => p.id == id);
    if (_currentProject?.id == id) {
      _currentProject = null;
      _disposeControllers();
    }
    notifyListeners();
  }

  Future<void> saveCurrentProject() async {
    if (_currentProject != null) {
      await ProjectStorageService.saveProject(_currentProject!);
    }
  }

  // Playback Control
  void togglePlay() {
    if (_isPlaying) {
      pause();
    } else {
      play();
    }
  }

  void play() {
    if (_currentProject == null || _currentProject!.clips.isEmpty) return;
    _isPlaying = true;

    final clip = selectedClip;
    if (clip != null &&
        !clip.isImage &&
        _videoController != null &&
        _videoController!.value.isInitialized) {
      _videoController!.setVolume(
        clip.isMuted ? 0.0 : clip.volume.clamp(0.0, 1.0),
      );
      _videoController!.play();
    }

    // Start background music with mixWithOthers / no audio focus steal so main video keeps moving
    if (_currentProject!.audioTracks.isNotEmpty) {
      final activeAudio = _currentProject!.audioTracks.first;
      if (!activeAudio.isMuted) {
        _playAudioTrackNonBlocking(activeAudio);
      }
    }

    _startPlaybackTicker();
    notifyListeners();
  }

  Future<void> _playAudioTrackNonBlocking(AudioTrack track) async {
    try {
      await _audioPlayer.setAudioContext(
        AudioContext(
          android: AudioContextAndroid(audioFocus: AndroidAudioFocus.none),
        ),
      );
      await _audioPlayer.setVolume(track.volume.clamp(0.0, 1.0));
      final Source src = track.audioUrl.startsWith('http')
          ? UrlSource(track.audioUrl)
          : DeviceFileSource(track.audioUrl);
      final offsetMs = (_currentTimeMs - track.startOnTimelineMs).clamp(
        0,
        track.durationMs,
      );
      await _audioPlayer.play(src, position: Duration(milliseconds: offsetMs));
    } catch (_) {}
  }

  void pause() {
    _isPlaying = false;
    _videoController?.pause();
    _audioPlayer.pause();
    _playbackTicker?.cancel();
    notifyListeners();
  }

  /// Smooth 60/120fps scrubbing: updates playheadNotifier immediately and
  /// pipelines native VideoPlayer seeks so the preview updates as fast as
  /// the hardware decoder can render without queuing/stuttering.
  void scrubTo(int ms) {
    if (_currentProject == null) return;
    final total = _currentProject!.totalDurationMs;
    _currentTimeMs = ms.clamp(0, total > 0 ? total : 0);
    playheadNotifier.value = _currentTimeMs;

    final prevClipIndex = _selectedClipIndex;
    _syncClipIndexToTime();

    if (_selectedClipIndex != prevClipIndex) {
      notifyListeners();
    }

    _scheduleLatestVideoSeek();
  }

  void _scheduleLatestVideoSeek() {
    if (_currentProject == null) return;
    int clipStartOnTimeline = 0;
    for (int i = 0; i < _selectedClipIndex; i++) {
      clipStartOnTimeline += _currentProject!.clips[i].effectiveDurationMs;
    }
    final offsetInsideClip = (_currentTimeMs - clipStartOnTimeline).clamp(
      0,
      3600000,
    );
    final clip = selectedClip;
    if (clip == null ||
        clip.isImage ||
        _videoController == null ||
        !_videoController!.value.isInitialized) {
      return;
    }
    final actualVideoMs =
        clip.trimStartMs + (offsetInsideClip * clip.speed).round();

    if (_isSeekingVideo) {
      _pendingSeekMs = actualVideoMs;
      return;
    }

    _isSeekingVideo = true;
    _pendingSeekMs = null;
    _videoController!
        .seekTo(Duration(milliseconds: actualVideoMs))
        .whenComplete(() {
          _isSeekingVideo = false;
          final nextMs = _pendingSeekMs;
          _pendingSeekMs = null;
          if (nextMs != null &&
              _videoController != null &&
              _videoController!.value.isInitialized) {
            _isSeekingVideo = true;
            _videoController!
                .seekTo(Duration(milliseconds: nextMs))
                .whenComplete(() {
                  _isSeekingVideo = false;
                });
          }
        });
  }

  void seekTo(int ms) {
    if (_currentProject == null) return;
    final total = _currentProject!.totalDurationMs;
    _currentTimeMs = ms.clamp(0, total > 0 ? total : 0);
    playheadNotifier.value = _currentTimeMs;

    // Sync active clip index based on playhead position
    _syncClipIndexToTime();
    _pendingSeekMs = null;
    _scheduleLatestVideoSeek();

    // Keep background audio in exact sync with playhead scrub
    if (_currentProject!.audioTracks.isNotEmpty) {
      _audioPlayer.seek(Duration(milliseconds: _currentTimeMs));
    }

    notifyListeners();
  }

  void _syncClipIndexToTime() {
    if (_currentProject == null || _currentProject!.clips.isEmpty) return;

    int accumulatedMs = 0;
    for (int i = 0; i < _currentProject!.clips.length; i++) {
      final clipDuration = _currentProject!.clips[i].effectiveDurationMs;
      if (_currentTimeMs >= accumulatedMs &&
          _currentTimeMs < accumulatedMs + clipDuration) {
        if (_selectedClipIndex != i) {
          _selectedClipIndex = i;
          _initVideoForCurrentClip();
        }
        break;
      }
      accumulatedMs += clipDuration;
    }
  }

  void _startPlaybackTicker() {
    _playbackTicker?.cancel();
    final stopwatch = Stopwatch()..start();
    int lastElapsedMs = 0;
    int lastNotifyMs = 0;

    _playbackTicker = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      if (!_isPlaying || _currentProject == null) {
        timer.cancel();
        stopwatch.stop();
        return;
      }

      final total = _currentProject!.totalDurationMs;
      if (total <= 0) return;

      final elapsedMs = stopwatch.elapsedMilliseconds;
      final deltaMs = elapsedMs - lastElapsedMs;
      lastElapsedMs = elapsedMs;
      if (deltaMs <= 0) return;

      final prevClipIndex = _selectedClipIndex;
      _currentTimeMs += deltaMs;

      if (_currentTimeMs >= total) {
        _currentTimeMs = 0;
        playheadNotifier.value = 0;
        pause();
        notifyListeners();
        return;
      }

      _syncClipIndexToTime();
      playheadNotifier.value = _currentTimeMs;

      // Throttle full tree rebuilds; playhead & time display listen to playheadNotifier at 60fps
      if (_selectedClipIndex != prevClipIndex ||
          (elapsedMs - lastNotifyMs) >= 100) {
        lastNotifyMs = elapsedMs;
        notifyListeners();
      }
    });
  }

  Future<void> _initVideoForCurrentClip() async {
    final oldController = _videoController;
    _videoController = null;
    notifyListeners();
    await oldController?.pause();
    await oldController?.dispose();

    final clip = selectedClip;
    if (clip == null || clip.isImage) return;

    try {
      final VideoPlayerController newController = clip.isRemote
          ? VideoPlayerController.networkUrl(
              Uri.parse(clip.path),
              videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
            )
          : VideoPlayerController.file(
              File(clip.path),
              videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
            );

      await newController.initialize();
      // Guard against rapid clip switches during async initialize
      if (selectedClip?.id != clip.id) {
        await newController.dispose();
        return;
      }
      _videoController = newController;
      newController.setLooping(true);
      newController.setVolume(clip.isMuted ? 0.0 : clip.volume.clamp(0.0, 1.0));
      newController.setPlaybackSpeed(clip.speed.clamp(0.25, 4.0));
      if (_isPlaying) {
        newController.play();
      }
      notifyListeners();
    } catch (_) {}
  }

  bool get isActiveItemMuted {
    final key = _activeLayerKey;
    if (key != null) {
      if (key.startsWith('audio_')) {
        final id = key.substring(6);
        final idx =
            _currentProject?.audioTracks.indexWhere((a) => a.id == id) ?? -1;
        if (idx != -1) return _currentProject!.audioTracks[idx].isMuted;
      } else if (key.startsWith('sticker_')) {
        final id = key.substring(8);
        final idx =
            _currentProject?.stickerLayers.indexWhere((s) => s.id == id) ?? -1;
        if (idx != -1) return _currentProject!.stickerLayers[idx].isMuted;
      } else if (key.startsWith('text_')) {
        return false;
      }
    }
    return selectedClip?.isMuted ?? false;
  }

  void toggleMuteActiveItem() {
    final key = _activeLayerKey;
    if (key != null) {
      if (key.startsWith('audio_')) {
        toggleMuteAudioTrack(key.substring(6));
        return;
      } else if (key.startsWith('sticker_')) {
        toggleMuteStickerLayer(key.substring(8));
        return;
      }
    }
    toggleMuteClip();
  }

  void toggleMuteStickerLayer(String id) {
    if (_currentProject == null) return;
    final idx = _currentProject!.stickerLayers.indexWhere((s) => s.id == id);
    if (idx == -1) return;
    _recordHistory();
    _currentProject!.stickerLayers[idx].isMuted =
        !_currentProject!.stickerLayers[idx].isMuted;
    saveCurrentProject();
    notifyListeners();
  }

  void toggleMuteClip([int? clipIndex]) {
    final idx = clipIndex ?? _selectedClipIndex;
    if (_currentProject == null || idx >= _currentProject!.clips.length) return;
    _recordHistory();
    final clip = _currentProject!.clips[idx];
    clip.isMuted = !clip.isMuted;
    if (idx == _selectedClipIndex) {
      _videoController?.setVolume(
        clip.isMuted ? 0.0 : clip.volume.clamp(0.0, 1.0),
      );
    }
    saveCurrentProject();
    notifyListeners();
  }

  // History recording for zero-fear editing
  void _recordHistory() {
    if (_currentProject != null) {
      _undoStack.add(jsonEncode(_currentProject!.toJson()));
      if (_undoStack.length > 25) {
        _undoStack.removeAt(0);
      }
      _redoStack.clear();
    }
  }

  void undo() {
    if (_undoStack.isNotEmpty && _currentProject != null) {
      _redoStack.add(jsonEncode(_currentProject!.toJson()));
      final previousState = _undoStack.removeLast();
      _currentProject = VideoProject.fromJson(jsonDecode(previousState));
      _selectedClipIndex = _selectedClipIndex.clamp(
        0,
        (_currentProject!.clips.length - 1).clamp(0, 999),
      );
      _initVideoForCurrentClip();
      saveCurrentProject();
      notifyListeners();
    }
  }

  void redo() {
    if (_redoStack.isNotEmpty && _currentProject != null) {
      _undoStack.add(jsonEncode(_currentProject!.toJson()));
      final nextState = _redoStack.removeLast();
      _currentProject = VideoProject.fromJson(jsonDecode(nextState));
      _selectedClipIndex = _selectedClipIndex.clamp(
        0,
        (_currentProject!.clips.length - 1).clamp(0, 999),
      );
      _initVideoForCurrentClip();
      saveCurrentProject();
      notifyListeners();
    }
  }

  // Timeline & Editing Tools
  void selectClip(int index) {
    if (_currentProject == null) return;
    if (index >= 0 && index < _currentProject!.clips.length) {
      _selectedClipIndex = index;
      _selectedAudioTrackId = null;
      _activeLayerKey = null;
      _initVideoForCurrentClip();
      notifyListeners();
    }
  }

  void selectAudioTrack(String? id) {
    _selectedAudioTrackId = id;
    if (id != null) {
      _activeLayerKey = 'audio_$id';
    }
    notifyListeners();
  }

  void setActiveLayer(String? key) {
    _activeLayerKey = key;
    if (key != null && key.startsWith('audio_')) {
      _selectedAudioTrackId = key.substring(6);
    } else {
      _selectedAudioTrackId = null;
    }
    notifyListeners();
  }

  void toggleMuteAudioTrack(String id) {
    if (_currentProject == null) return;
    final idx = _currentProject!.audioTracks.indexWhere((a) => a.id == id);
    if (idx == -1) return;
    _recordHistory();
    final track = _currentProject!.audioTracks[idx];
    track.isMuted = !track.isMuted;
    if (track.isMuted) {
      _audioPlayer.setVolume(0.0);
    } else {
      _audioPlayer.setVolume(track.volume.clamp(0.0, 1.0));
    }
    saveCurrentProject();
    notifyListeners();
  }

  void addClips(List<VideoClip> newClips) {
    if (_currentProject == null) return;
    _recordHistory();
    _currentProject!.clips.addAll(newClips);
    if (_currentProject!.thumbnailUrl.isEmpty && newClips.isNotEmpty) {
      _currentProject!.thumbnailUrl = newClips.first.thumbnailUrl;
    }
    saveCurrentProject();
    notifyListeners();
  }

  void removeClip(int index) {
    if (_currentProject == null || _currentProject!.clips.length <= 1) return;
    // Protect the initial clip (index 0); only clips added after it can be deleted
    if (index <= 0 || index >= _currentProject!.clips.length) return;
    _recordHistory();
    _currentProject!.clips.removeAt(index);
    if (_selectedClipIndex >= _currentProject!.clips.length) {
      _selectedClipIndex = (_currentProject!.clips.length - 1).clamp(0, 999);
    }
    _initVideoForCurrentClip();
    saveCurrentProject();
    notifyListeners();
  }

  void reorderClips(int oldIndex, int newIndex) {
    if (_currentProject == null) return;
    _recordHistory();
    if (newIndex > oldIndex) newIndex -= 1;
    final item = _currentProject!.clips.removeAt(oldIndex);
    _currentProject!.clips.insert(newIndex, item);
    _selectedClipIndex = newIndex;
    saveCurrentProject();
    notifyListeners();
  }

  void splitClipAtPlayhead() {
    if (_currentProject == null || selectedClip == null) return;
    final clip = selectedClip!;

    _recordHistory();

    // Calculate exact playhead position relative to this clip
    int clipStartOnTimeline = 0;
    for (int i = 0; i < _selectedClipIndex; i++) {
      clipStartOnTimeline += _currentProject!.clips[i].effectiveDurationMs;
    }

    final offsetWithinClipMs = _currentTimeMs - clipStartOnTimeline;
    final effectiveDuration = clip.effectiveDurationMs;

    int splitOffsetMs;
    // If the playhead is located inside this clip with at least 250ms on each side
    if (offsetWithinClipMs >= 250 &&
        offsetWithinClipMs <= effectiveDuration - 250) {
      splitOffsetMs = (offsetWithinClipMs * clip.speed).round();
    } else {
      // Fallback to exact midpoint
      splitOffsetMs = ((clip.trimEndMs - clip.trimStartMs) / 2).round();
    }

    final clipA = clip.copyWith(
      id: const Uuid().v4(),
      trimEndMs: clip.trimStartMs + splitOffsetMs,
    );

    final clipB = clip.copyWith(
      id: const Uuid().v4(),
      trimStartMs: clip.trimStartMs + splitOffsetMs,
    );

    final splitEffectiveMs = (splitOffsetMs / clip.speed).round();
    clipA.keyframes.retainWhere((k) => k.offsetMs <= splitEffectiveMs);
    clipB.keyframes = clipB.keyframes
        .where((k) => k.offsetMs > splitEffectiveMs)
        .map((k) => k.copyWith(offsetMs: k.offsetMs - splitEffectiveMs))
        .toList();

    _currentProject!.clips.removeAt(_selectedClipIndex);
    _currentProject!.clips.insert(_selectedClipIndex, clipA);
    _currentProject!.clips.insert(_selectedClipIndex + 1, clipB);

    _initVideoForCurrentClip();
    saveCurrentProject();
    notifyListeners();
  }

  void snapshotHistory() {
    _recordHistory();
  }

  void updateTrim(
    int clipIndex,
    int startMs,
    int endMs, {
    bool save = true,
    bool recordHistory = true,
  }) {
    if (_currentProject == null || clipIndex >= _currentProject!.clips.length)
      return;
    if (recordHistory) _recordHistory();
    final clip = _currentProject!.clips[clipIndex];
    clip.trimStartMs = startMs.clamp(0, clip.durationMs);
    clip.trimEndMs = endMs.clamp(clip.trimStartMs + 200, clip.durationMs);
    if (save) saveCurrentProject();
    notifyListeners();
  }

  void updateClipSpeed(int clipIndex, double speed) {
    if (_currentProject == null || clipIndex >= _currentProject!.clips.length)
      return;
    _recordHistory();
    _currentProject!.clips[clipIndex].speed = speed;
    _videoController?.setPlaybackSpeed(speed.clamp(0.25, 4.0));
    saveCurrentProject();
    notifyListeners();
  }

  void updateClipVolume(int clipIndex, double volume, bool isMuted) {
    if (_currentProject == null || clipIndex >= _currentProject!.clips.length)
      return;
    final clip = _currentProject!.clips[clipIndex];
    clip.volume = volume;
    clip.isMuted = isMuted;
    _videoController?.setVolume(isMuted ? 0.0 : volume.clamp(0.0, 1.0));
    saveCurrentProject();
    notifyListeners();
  }

  void setClipFilter(int clipIndex, String filterId) {
    if (_currentProject == null || clipIndex >= _currentProject!.clips.length)
      return;
    _recordHistory();
    _currentProject!.clips[clipIndex].filterId = filterId;
    saveCurrentProject();
    notifyListeners();
  }

  void updateClipAdjustments(
    int clipIndex, {
    double? brightness,
    double? contrast,
    double? saturation,
  }) {
    if (_currentProject == null || clipIndex >= _currentProject!.clips.length)
      return;
    _recordHistory();
    final clip = _currentProject!.clips[clipIndex];
    if (brightness != null) clip.brightness = brightness;
    if (contrast != null) clip.contrast = contrast;
    if (saturation != null) clip.saturation = saturation;
    saveCurrentProject();
    notifyListeners();
  }

  void rotateClip(int clipIndex) {
    if (_currentProject == null || clipIndex >= _currentProject!.clips.length)
      return;
    _recordHistory();
    final clip = _currentProject!.clips[clipIndex];
    clip.rotationDegrees = (clip.rotationDegrees + 90) % 360;
    saveCurrentProject();
    notifyListeners();
  }

  void flipClip(int clipIndex) {
    if (_currentProject == null || clipIndex >= _currentProject!.clips.length)
      return;
    _recordHistory();
    final clip = _currentProject!.clips[clipIndex];
    clip.isFlippedHorizontally = !clip.isFlippedHorizontally;
    saveCurrentProject();
    notifyListeners();
  }

  void setTransition(int clipIndex, VideoTransitionType transition) {
    if (_currentProject == null || clipIndex >= _currentProject!.clips.length)
      return;
    _recordHistory();
    _currentProject!.clips[clipIndex].transition = transition;
    saveCurrentProject();
    notifyListeners();
  }

  void setTransitionToAll(VideoTransitionType transition) {
    if (_currentProject == null) return;
    _recordHistory();
    for (final clip in _currentProject!.clips) {
      clip.transition = transition;
    }
    saveCurrentProject();
    notifyListeners();
  }

  void reverseClip([int? clipIndex]) {
    final idx = clipIndex ?? _selectedClipIndex;
    if (_currentProject == null || idx >= _currentProject!.clips.length) return;
    _recordHistory();
    final clip = _currentProject!.clips[idx];
    final originalStart = clip.trimStartMs;
    clip.trimStartMs = (clip.durationMs - clip.trimEndMs).clamp(
      0,
      clip.durationMs,
    );
    clip.trimEndMs = (clip.durationMs - originalStart).clamp(
      clip.trimStartMs + 200,
      clip.durationMs,
    );
    saveCurrentProject();
    notifyListeners();
  }

  Future<bool> extractAndAddAudioFromVideo(
    String videoPath, [
    String? title,
  ]) async {
    if (_currentProject == null) return false;
    try {
      final cacheDir = await getTemporaryDirectory();
      final id = const Uuid().v4();
      final outputPath = '${cacheDir.path}/extracted_${id}.m4a';
      const platform = MethodChannel('com.vidcut.videoeditor/media_engine');
      final resultPath = await platform.invokeMethod<String>(
        'extractAudioFromVideo',
        {'videoPath': videoPath, 'outputPath': outputPath},
      );

      if (resultPath != null &&
          await File(resultPath).exists() &&
          await File(resultPath).length() > 0) {
        final track = AudioTrack(
          id: id,
          title: title ?? 'Extracted Audio',
          artist: 'Extracted from Video',
          audioUrl: resultPath,
          durationMs: _currentProject!.totalDurationMs,
          volume: 1.0,
        );
        addAudioTrack(track);
        return true;
      }
    } catch (e) {
      debugPrint('Error extracting audio from video: $e');
    }
    return false;
  }

  void setAspectRatio(AspectRatioPreset ratio) {
    if (_currentProject == null) return;
    _recordHistory();
    _currentProject!.aspectRatio = ratio;
    saveCurrentProject();
    notifyListeners();
  }

  // Audio Layers
  void addAudioTrack(AudioTrack track) {
    if (_currentProject == null) return;
    _recordHistory();
    _currentProject!.audioTracks.add(track);
    _activeLayerKey = 'audio_${track.id}';
    _selectedAudioTrackId = track.id;
    saveCurrentProject();
    notifyListeners();
  }

  void removeAudioTrack(String id) {
    if (_currentProject == null) return;
    _recordHistory();
    _currentProject!.audioTracks.removeWhere((a) => a.id == id);
    if (_selectedAudioTrackId == id) {
      _selectedAudioTrackId = null;
    }
    if (_activeLayerKey == 'audio_$id') {
      _activeLayerKey = null;
    }
    _audioPlayer.stop();
    saveCurrentProject();
    notifyListeners();
  }

  // Text Layers
  void addTextLayer(TextLayer layer) {
    if (_currentProject == null) return;
    _recordHistory();
    _currentProject!.textLayers.add(layer);
    _activeLayerKey = 'text_${layer.id}';
    _selectedAudioTrackId = null;
    saveCurrentProject();
    notifyListeners();
  }

  void updateTextLayer(TextLayer layer) {
    if (_currentProject == null) return;
    _recordHistory();
    final idx = _currentProject!.textLayers.indexWhere((t) => t.id == layer.id);
    if (idx != -1) {
      _currentProject!.textLayers[idx] = layer;
      saveCurrentProject();
      notifyListeners();
    }
  }

  void removeTextLayer(String id) {
    if (_currentProject == null) return;
    _recordHistory();
    _currentProject!.textLayers.removeWhere((t) => t.id == id);
    if (_activeLayerKey == 'text_$id') {
      _activeLayerKey = null;
    }
    saveCurrentProject();
    notifyListeners();
  }

  // Sticker Layers
  void addStickerLayer(StickerLayer layer) {
    if (_currentProject == null) return;
    _recordHistory();
    _currentProject!.stickerLayers.add(layer);
    _activeLayerKey = 'sticker_${layer.id}';
    _selectedAudioTrackId = null;
    saveCurrentProject();
    notifyListeners();
  }

  void moveOverlayLayer(String key, int newStartMs, {bool save = false}) {
    if (_currentProject == null) return;
    final total = _currentProject!.totalDurationMs;
    final clampedStart = newStartMs.clamp(0, total > 0 ? total : 0);

    if (key.startsWith('audio_')) {
      final id = key.substring(6);
      final idx = _currentProject!.audioTracks.indexWhere((a) => a.id == id);
      if (idx != -1) {
        _currentProject!.audioTracks[idx].startOnTimelineMs = clampedStart;
      }
    } else if (key.startsWith('text_')) {
      final id = key.substring(5);
      final idx = _currentProject!.textLayers.indexWhere((t) => t.id == id);
      if (idx != -1) {
        _currentProject!.textLayers[idx].startOnTimelineMs = clampedStart;
      }
    } else if (key.startsWith('sticker_')) {
      final id = key.substring(8);
      final idx = _currentProject!.stickerLayers.indexWhere((s) => s.id == id);
      if (idx != -1) {
        _currentProject!.stickerLayers[idx].startOnTimelineMs = clampedStart;
      }
    }

    if (save) {
      saveCurrentProject();
    }
    notifyListeners();
  }

  void trimOverlayLayer(
    String key,
    int newStartMs,
    int newDurationMs, {
    bool save = false,
  }) {
    if (_currentProject == null) return;
    final clampedStart = newStartMs < 0 ? 0 : newStartMs;
    final clampedDur = newDurationMs < 400 ? 400 : newDurationMs;

    if (key.startsWith('audio_')) {
      final id = key.substring(6);
      final idx = _currentProject!.audioTracks.indexWhere((a) => a.id == id);
      if (idx != -1) {
        _currentProject!.audioTracks[idx].startOnTimelineMs = clampedStart;
        _currentProject!.audioTracks[idx].durationMs = clampedDur;
      }
    } else if (key.startsWith('text_')) {
      final id = key.substring(5);
      final idx = _currentProject!.textLayers.indexWhere((t) => t.id == id);
      if (idx != -1) {
        _currentProject!.textLayers[idx].startOnTimelineMs = clampedStart;
        _currentProject!.textLayers[idx].durationMs = clampedDur;
      }
    } else if (key.startsWith('sticker_')) {
      final id = key.substring(8);
      final idx = _currentProject!.stickerLayers.indexWhere((s) => s.id == id);
      if (idx != -1) {
        _currentProject!.stickerLayers[idx].startOnTimelineMs = clampedStart;
        _currentProject!.stickerLayers[idx].durationMs = clampedDur;
      }
    }

    if (save) {
      saveCurrentProject();
    }
    notifyListeners();
  }

  bool splitActiveLayerAtPlayhead() {
    if (_currentProject == null) return false;
    final key = _activeLayerKey;
    if (key == null) {
      splitClipAtPlayhead();
      return true;
    }

    if (key.startsWith('audio_')) {
      final id = key.substring(6);
      final idx = _currentProject!.audioTracks.indexWhere((a) => a.id == id);
      if (idx == -1) return false;
      final track = _currentProject!.audioTracks[idx];
      final endMs = track.startOnTimelineMs + track.durationMs;
      if (_currentTimeMs <= track.startOnTimelineMs + 300 ||
          _currentTimeMs >= endMs - 300) {
        return false;
      }
      _recordHistory();
      final firstDur = _currentTimeMs - track.startOnTimelineMs;
      final secondDur = endMs - _currentTimeMs;
      track.durationMs = firstDur;
      final second = track.copyWith(
        id: const Uuid().v4(),
        startOnTimelineMs: _currentTimeMs,
        durationMs: secondDur,
      );
      _currentProject!.audioTracks.insert(idx + 1, second);
      _activeLayerKey = 'audio_${second.id}';
      _selectedAudioTrackId = second.id;
      saveCurrentProject();
      notifyListeners();
      return true;
    } else if (key.startsWith('text_')) {
      final id = key.substring(5);
      final idx = _currentProject!.textLayers.indexWhere((t) => t.id == id);
      if (idx == -1) return false;
      final layer = _currentProject!.textLayers[idx];
      final endMs = layer.startOnTimelineMs + layer.durationMs;
      if (_currentTimeMs <= layer.startOnTimelineMs + 300 ||
          _currentTimeMs >= endMs - 300) {
        return false;
      }
      _recordHistory();
      final firstDur = _currentTimeMs - layer.startOnTimelineMs;
      final secondDur = endMs - _currentTimeMs;
      layer.durationMs = firstDur;
      final second = layer.copyWith(
        id: const Uuid().v4(),
        startOnTimelineMs: _currentTimeMs,
        durationMs: secondDur,
      );
      _currentProject!.textLayers.insert(idx + 1, second);
      _activeLayerKey = 'text_${second.id}';
      saveCurrentProject();
      notifyListeners();
      return true;
    } else if (key.startsWith('sticker_')) {
      final id = key.substring(8);
      final idx = _currentProject!.stickerLayers.indexWhere((s) => s.id == id);
      if (idx == -1) return false;
      final layer = _currentProject!.stickerLayers[idx];
      final endMs = layer.startOnTimelineMs + layer.durationMs;
      if (_currentTimeMs <= layer.startOnTimelineMs + 300 ||
          _currentTimeMs >= endMs - 300) {
        return false;
      }
      _recordHistory();
      final firstDur = _currentTimeMs - layer.startOnTimelineMs;
      final secondDur = endMs - _currentTimeMs;
      layer.durationMs = firstDur;
      final second = layer.copyWith(
        id: const Uuid().v4(),
        startOnTimelineMs: _currentTimeMs,
        durationMs: secondDur,
      );
      _currentProject!.stickerLayers.insert(idx + 1, second);
      _activeLayerKey = 'sticker_${second.id}';
      saveCurrentProject();
      notifyListeners();
      return true;
    }
    return false;
  }

  String? get _keyframeTargetKey {
    final key = _activeLayerKey;
    if (key != null &&
        (key.startsWith('sticker_') || key.startsWith('text_'))) {
      return key;
    }
    if (key != null) return null;
    if (_currentProject == null ||
        _selectedClipIndex < 0 ||
        _selectedClipIndex >= _currentProject!.clips.length) {
      return null;
    }
    return 'clip_${_currentProject!.clips[_selectedClipIndex].id}';
  }

  int _clipStartOnTimelineMs(int index) {
    var start = 0;
    for (var i = 0; i < index && i < _currentProject!.clips.length; i++) {
      start += _currentProject!.clips[i].effectiveDurationMs;
    }
    return start;
  }

  bool get canKeyframeActiveLayer {
    return _keyframeTargetKey != null;
  }

  bool get hasKeyframeAtPlayhead {
    final key = _keyframeTargetKey;
    if (key == null || _currentProject == null) return false;
    if (key.startsWith('sticker_')) {
      final id = key.substring(8);
      final idx = _currentProject!.stickerLayers.indexWhere((s) => s.id == id);
      if (idx == -1) return false;
      final layer = _currentProject!.stickerLayers[idx];
      final offset = (_currentTimeMs - layer.startOnTimelineMs).clamp(
        0,
        layer.durationMs,
      );
      return layer.keyframes.any((k) => (k.offsetMs - offset).abs() <= 200);
    } else if (key.startsWith('text_')) {
      final id = key.substring(5);
      final idx = _currentProject!.textLayers.indexWhere((t) => t.id == id);
      if (idx == -1) return false;
      final layer = _currentProject!.textLayers[idx];
      final offset = (_currentTimeMs - layer.startOnTimelineMs).clamp(
        0,
        layer.durationMs,
      );
      return layer.keyframes.any((k) => (k.offsetMs - offset).abs() <= 200);
    } else if (key.startsWith('clip_')) {
      final idx = _currentProject!.clips.indexWhere(
        (c) => c.id == key.substring(5),
      );
      if (idx == -1) return false;
      final clip = _currentProject!.clips[idx];
      final start = _clipStartOnTimelineMs(idx);
      if (_currentTimeMs < start ||
          _currentTimeMs > start + clip.effectiveDurationMs) {
        return false;
      }
      final offset = (_currentTimeMs - start).clamp(
        0,
        clip.effectiveDurationMs,
      );
      return clip.keyframes.any((k) => (k.offsetMs - offset).abs() <= 200);
    }
    return false;
  }

  void toggleKeyframeAtPlayhead() {
    final key = _keyframeTargetKey;
    if (key == null || _currentProject == null) return;

    if (key.startsWith('sticker_')) {
      final id = key.substring(8);
      final idx = _currentProject!.stickerLayers.indexWhere((s) => s.id == id);
      if (idx == -1) return;
      final layer = _currentProject!.stickerLayers[idx];
      final offset = (_currentTimeMs - layer.startOnTimelineMs).clamp(
        0,
        layer.durationMs,
      );
      _recordHistory();
      final existingIdx = layer.keyframes.indexWhere(
        (k) => (k.offsetMs - offset).abs() <= 200,
      );
      if (existingIdx != -1) {
        layer.keyframes.removeAt(existingIdx);
      } else {
        final interp = OverlayKeyframe.interpolate(layer.keyframes, offset);
        layer.keyframes.add(
          OverlayKeyframe(
            offsetMs: offset,
            xPercent: interp?.xPercent ?? layer.xPercent,
            yPercent: interp?.yPercent ?? layer.yPercent,
            scale: interp?.scale ?? layer.scale,
            rotation: interp?.rotation ?? layer.rotation,
          ),
        );
        layer.keyframes.sort((a, b) => a.offsetMs.compareTo(b.offsetMs));
      }
      saveCurrentProject();
      notifyListeners();
    } else if (key.startsWith('text_')) {
      final id = key.substring(5);
      final idx = _currentProject!.textLayers.indexWhere((t) => t.id == id);
      if (idx == -1) return;
      final layer = _currentProject!.textLayers[idx];
      final offset = (_currentTimeMs - layer.startOnTimelineMs).clamp(
        0,
        layer.durationMs,
      );
      _recordHistory();
      final existingIdx = layer.keyframes.indexWhere(
        (k) => (k.offsetMs - offset).abs() <= 200,
      );
      if (existingIdx != -1) {
        layer.keyframes.removeAt(existingIdx);
      } else {
        final interp = OverlayKeyframe.interpolate(layer.keyframes, offset);
        layer.keyframes.add(
          OverlayKeyframe(
            offsetMs: offset,
            xPercent: interp?.xPercent ?? layer.xPercent,
            yPercent: interp?.yPercent ?? layer.yPercent,
          ),
        );
        layer.keyframes.sort((a, b) => a.offsetMs.compareTo(b.offsetMs));
      }
      saveCurrentProject();
      notifyListeners();
    } else if (key.startsWith('clip_')) {
      final idx = _currentProject!.clips.indexWhere(
        (c) => c.id == key.substring(5),
      );
      if (idx == -1) return;
      final clip = _currentProject!.clips[idx];
      final start = _clipStartOnTimelineMs(idx);
      if (_currentTimeMs < start ||
          _currentTimeMs > start + clip.effectiveDurationMs) {
        return;
      }
      final offset = (_currentTimeMs - start).clamp(
        0,
        clip.effectiveDurationMs,
      );
      _recordHistory();
      final existingIdx = clip.keyframes.indexWhere(
        (k) => (k.offsetMs - offset).abs() <= 200,
      );
      if (existingIdx != -1) {
        clip.keyframes.removeAt(existingIdx);
      } else {
        final interp = OverlayKeyframe.interpolate(clip.keyframes, offset);
        clip.keyframes.add(
          OverlayKeyframe(
            offsetMs: offset,
            xPercent: interp?.xPercent ?? clip.transformOffsetX,
            yPercent: interp?.yPercent ?? clip.transformOffsetY,
            scale: interp?.scale ?? clip.transformScale,
            rotation: interp?.rotation ?? clip.rotationDegrees * 0.0174532925,
          ),
        );
        clip.keyframes.sort((a, b) => a.offsetMs.compareTo(b.offsetMs));
      }
      saveCurrentProject();
      notifyListeners();
    }
  }

  void recordAutoKeyframeIfPresent(String key) {
    if (_currentProject == null) return;
    if (key.startsWith('sticker_')) {
      final id = key.substring(8);
      final idx = _currentProject!.stickerLayers.indexWhere((s) => s.id == id);
      if (idx == -1) return;
      final layer = _currentProject!.stickerLayers[idx];
      if (layer.keyframes.isEmpty) return;
      final offset = (_currentTimeMs - layer.startOnTimelineMs).clamp(
        0,
        layer.durationMs,
      );
      final existingIdx = layer.keyframes.indexWhere(
        (k) => (k.offsetMs - offset).abs() <= 200,
      );
      if (existingIdx != -1) {
        layer.keyframes[existingIdx]
          ..xPercent = layer.xPercent
          ..yPercent = layer.yPercent
          ..scale = layer.scale
          ..rotation = layer.rotation;
      } else {
        layer.keyframes.add(
          OverlayKeyframe(
            offsetMs: offset,
            xPercent: layer.xPercent,
            yPercent: layer.yPercent,
            scale: layer.scale,
            rotation: layer.rotation,
          ),
        );
        layer.keyframes.sort((a, b) => a.offsetMs.compareTo(b.offsetMs));
      }
      notifyListeners();
    } else if (key.startsWith('text_')) {
      final id = key.substring(5);
      final idx = _currentProject!.textLayers.indexWhere((t) => t.id == id);
      if (idx == -1) return;
      final layer = _currentProject!.textLayers[idx];
      if (layer.keyframes.isEmpty) return;
      final offset = (_currentTimeMs - layer.startOnTimelineMs).clamp(
        0,
        layer.durationMs,
      );
      final existingIdx = layer.keyframes.indexWhere(
        (k) => (k.offsetMs - offset).abs() <= 200,
      );
      if (existingIdx != -1) {
        layer.keyframes[existingIdx]
          ..xPercent = layer.xPercent
          ..yPercent = layer.yPercent;
      } else {
        layer.keyframes.add(
          OverlayKeyframe(
            offsetMs: offset,
            xPercent: layer.xPercent,
            yPercent: layer.yPercent,
          ),
        );
        layer.keyframes.sort((a, b) => a.offsetMs.compareTo(b.offsetMs));
      }
      notifyListeners();
    } else if (key.startsWith('clip_')) {
      final idx = _currentProject!.clips.indexWhere(
        (c) => c.id == key.substring(5),
      );
      if (idx == -1) return;
      final clip = _currentProject!.clips[idx];
      final start = _clipStartOnTimelineMs(idx);
      if (_currentTimeMs < start ||
          _currentTimeMs > start + clip.effectiveDurationMs) {
        return;
      }
      final offset = (_currentTimeMs - start).clamp(
        0,
        clip.effectiveDurationMs,
      );
      if (clip.keyframes.isNotEmpty) {
        final existingIdx = clip.keyframes.indexWhere(
          (k) => (k.offsetMs - offset).abs() <= 200,
        );
        if (existingIdx != -1) {
          clip.keyframes[existingIdx]
            ..xPercent = clip.transformOffsetX
            ..yPercent = clip.transformOffsetY
            ..scale = clip.transformScale
            ..rotation = clip.rotationDegrees * 0.0174532925;
        } else {
          clip.keyframes.add(
            OverlayKeyframe(
              offsetMs: offset,
              xPercent: clip.transformOffsetX,
              yPercent: clip.transformOffsetY,
              scale: clip.transformScale,
              rotation: clip.rotationDegrees * 0.0174532925,
            ),
          );
          clip.keyframes.sort((a, b) => a.offsetMs.compareTo(b.offsetMs));
        }
      }
      notifyListeners();
    }
  }

  void removeStickerLayer(String id) {
    if (_currentProject == null) return;
    _recordHistory();
    _currentProject!.stickerLayers.removeWhere((s) => s.id == id);
    if (_activeLayerKey == 'sticker_$id') {
      _activeLayerKey = null;
    }
    saveCurrentProject();
    notifyListeners();
  }

  void _disposeControllers() {
    _playbackTicker?.cancel();
    _videoController?.dispose();
    _videoController = null;
    _audioPlayer.stop();
  }

  @override
  void dispose() {
    _disposeControllers();
    playheadNotifier.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }
}
