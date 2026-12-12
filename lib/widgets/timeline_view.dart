import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/editor_provider.dart';
import '../core/theme.dart';
import '../core/constants.dart';
import 'text_editor_dialog.dart';

class TimelineView extends StatefulWidget {
  final EditorProvider provider;
  final VoidCallback onAddClip;

  const TimelineView({
    super.key,
    required this.provider,
    required this.onAddClip,
  });

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

class _TimelineOverlayItem {
  final String key;
  final String title;
  final String kind; // 'audio', 'text', 'sticker'
  final Color color;
  final int startMs;
  final int durationMs;
  final dynamic data;

  const _TimelineOverlayItem({
    required this.key,
    required this.title,
    required this.kind,
    required this.color,
    required this.startMs,
    required this.durationMs,
    required this.data,
  });
}

class _TimelineViewState extends State<TimelineView> {
  double _pixelsPerSecond = 35.0; // Zoom level
  final ScrollController _scrollController = ScrollController();
  bool _isSyncingScroll = false;

  bool _isUserDraggingScroll = false;
  String? _draggingOverlayKey;
  int _dragOriginStartMs = 0;

  // Cumulative trim-drag state: bar follows finger directly (fast, no per-event save/history)
  static const double _trimSensitivity = 1.4;
  double _trimDragStartGlobalX = 0;
  int _trimOriginStartMs = 0;
  int _trimOriginDurationMs = 0;
  int _trimOriginEndMs = 0;
  int _trimOriginTrimStartMs = 0;
  int _trimOriginTrimEndMs = 0;
  int _trimLastStartMs = 0;
  int _trimLastDurationMs = 0;
  int _trimLastTrimStartMs = 0;
  int _trimLastTrimEndMs = 0;
  int? _leftTrimShiftClipIndex;
  double _leftTrimShiftPx = 0;

  int _trimDeltaMs(double totalDxPx) =>
      ((totalDxPx * _trimSensitivity / _pixelsPerSecond) * 1000).round();

  @override
  void initState() {
    super.initState();
    widget.provider.playheadNotifier.addListener(_onPlayheadChanged);
  }

  @override
  void dispose() {
    widget.provider.playheadNotifier.removeListener(_onPlayheadChanged);
    _scrollController.dispose();
    super.dispose();
  }

  void _onPlayheadChanged() {
    if (!_scrollController.hasClients || _isUserDraggingScroll) return;
    // Only drive scroll programmatically during playback or explicit jump-to-start
    if (!widget.provider.isPlaying &&
        widget.provider.playheadNotifier.value != 0)
      return;

    final targetOffset =
        (widget.provider.playheadNotifier.value / 1000.0) * _pixelsPerSecond;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final clamped = targetOffset.clamp(0.0, maxScroll);
    if ((_scrollController.offset - clamped).abs() > 0.5) {
      _isSyncingScroll = true;
      _scrollController.jumpTo(clamped);
      _isSyncingScroll = false;
    }
  }

  List<_TimelineOverlayItem> _collectOverlayItems(dynamic project) {
    final list = <_TimelineOverlayItem>[];
    for (final a in project.audioTracks) {
      list.add(
        _TimelineOverlayItem(
          key: 'audio_${a.id}',
          title: a.title,
          kind: 'audio',
          color: AppTheme.amberHandle,
          startMs: a.startOnTimelineMs,
          durationMs: a.durationMs,
          data: a,
        ),
      );
    }
    for (final t in project.textLayers) {
      list.add(
        _TimelineOverlayItem(
          key: 'text_${t.id}',
          title: t.text,
          kind: 'text',
          color: AppTheme.primaryLight,
          startMs: t.startOnTimelineMs,
          durationMs: t.durationMs,
          data: t,
        ),
      );
    }
    for (final s in project.stickerLayers) {
      final isFilePath = s.content.contains('/') || s.content.contains('\\');
      final displayTitle = isFilePath
          ? 'PIP: ${s.content.split(RegExp(r'[/\\]')).last}'
          : s.content;
      list.add(
        _TimelineOverlayItem(
          key: 'sticker_${s.id}',
          title: displayTitle,
          kind: 'sticker',
          color: AppTheme.emeraldGreen,
          startMs: s.startOnTimelineMs,
          durationMs: s.durationMs,
          data: s,
        ),
      );
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.provider.currentProject;
    if (project == null) return const SizedBox.shrink();

    final totalSeconds = (project.totalDurationMs / 1000).clamp(1.0, 600.0);
    double actualClipsWidth = 0.0;
    for (int i = 0; i < project.clips.length; i++) {
      final w =
          ((project.clips[i].effectiveDurationMs / 1000) * _pixelsPerSecond)
              .clamp(55.0, 1200.0);
      actualClipsWidth += w + 4.0; // +4 for horizontal margin (2 each side)
      if (i < project.clips.length - 1)
        actualClipsWidth += 22.0; // transition square badge
    }
    final timelineWidth = actualClipsWidth > (totalSeconds * _pixelsPerSecond)
        ? actualClipsWidth
        : totalSeconds * _pixelsPerSecond;
    final overlays = _collectOverlayItems(project);

    String? effectiveActiveKey;
    if (overlays.isNotEmpty) {
      final requested = widget.provider.activeLayerKey;
      if (requested != null && overlays.any((o) => o.key == requested)) {
        effectiveActiveKey = requested;
      }
    }

    String? effectiveActiveKind;
    if (effectiveActiveKey != null) {
      effectiveActiveKind = overlays
          .firstWhere((o) => o.key == effectiveActiveKey)
          .kind;
    }

    final collapsedItems = overlays
        .where((o) => o.kind != effectiveActiveKind)
        .toList();
    final expandedItems = overlays
        .where((o) => o.kind == effectiveActiveKind)
        .toList();
    final isOriginalMuted = widget.provider.selectedClip?.isMuted ?? false;

    return Container(
      height: 158,
      decoration: const BoxDecoration(
        color: AppTheme.background,
        border: Border(top: BorderSide(color: AppTheme.stroke, width: 0.6)),
      ),
      child: Column(
        children: [
          // 1. Center-Playhead Scrollable Multi-Track Timeline (YouCut style, VidCut dark theme)
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final halfWidth = constraints.maxWidth / 2;

                return Stack(
                  children: [
                    NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (_isSyncingScroll || !_scrollController.hasClients) {
                          return false;
                        }
                        if (notification is ScrollStartNotification &&
                            notification.dragDetails != null) {
                          // User grabbed the timeline — pause playback so they can scrub immediately
                          _isUserDraggingScroll = true;
                          if (widget.provider.isPlaying) {
                            widget.provider.pause();
                          }
                        } else if (notification is ScrollUpdateNotification &&
                            _isUserDraggingScroll) {
                          final newMs =
                              ((_scrollController.offset / _pixelsPerSecond) *
                                      1000)
                                  .round()
                                  .clamp(0, project.totalDurationMs);
                          widget.provider.scrubTo(newMs);
                        } else if (notification is ScrollEndNotification &&
                            _isUserDraggingScroll) {
                          _isUserDraggingScroll = false;
                          final finalMs =
                              ((_scrollController.offset / _pixelsPerSecond) *
                                      1000)
                                  .round()
                                  .clamp(0, project.totalDurationMs);
                          widget.provider.seekTo(finalMs);
                        }
                        return false;
                      },
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        padding: EdgeInsets.symmetric(horizontal: halfWidth),
                        child: SizedBox(
                          width: timelineWidth,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              // A. Collapsed thin colored lines for inactive layers
                              if (collapsedItems.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: collapsedItems
                                        .map(
                                          (item) => _buildCollapsedLine(
                                            item,
                                            timelineWidth,
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ),

                              // B. Expanded Active Secondary Track Row (keeps split segments side-by-side)
                              if (expandedItems.isNotEmpty) ...[
                                SizedBox(
                                  height: 28,
                                  width: timelineWidth,
                                  child: Stack(
                                    children: expandedItems
                                        .map(
                                          (item) => _buildExpandedOverlayBar(
                                            item,
                                            timelineWidth,
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ),
                                const SizedBox(height: 6),
                              ],

                              // C. Main Video Track
                              SizedBox(
                                height: 46,
                                width: timelineWidth,
                                child: _buildVideoTrack(project),
                              ),
                              const SizedBox(height: 6),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // D. Fixed Center Vertical Red Playhead Needle
                    Positioned(
                      left: halfWidth - 1,
                      top: 0,
                      bottom: 0,
                      width: 2,
                      child: IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppTheme.redPlayhead,
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.redPlayhead.withOpacity(0.5),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // E. Left-pinned Mute Audio + Floating '+' Add Clip Button (YouCut style)
                    Positioned(
                      left: 6,
                      bottom: 10,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            onTap: () => widget.provider.toggleMuteClip(),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 4,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isOriginalMuted
                                        ? Icons.volume_off_rounded
                                        : Icons.volume_up_rounded,
                                    size: 16,
                                    color: isOriginalMuted
                                        ? AppTheme.redPlayhead
                                        : Colors.white70,
                                  ),
                                  Text(
                                    isOriginalMuted ? 'Muted' : 'Mute',
                                    style: TextStyle(
                                      fontSize: 8,
                                      color: isOriginalMuted
                                          ? AppTheme.redPlayhead
                                          : Colors.white54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: widget.onAddClip,
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppTheme.primary,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppTheme.primary.withOpacity(0.45),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.add_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          // 2. Clean Bottom Time Footer (Centered elapsed time under center line, Right Total)
          Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            color: AppTheme.background,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () {
                          setState(() {
                            _pixelsPerSecond = (_pixelsPerSecond - 8.0).clamp(
                              18.0,
                              70.0,
                            );
                          });
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(
                            Icons.zoom_out,
                            size: 14,
                            color: Colors.white38,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () {
                          setState(() {
                            _pixelsPerSecond = (_pixelsPerSecond + 8.0).clamp(
                              18.0,
                              70.0,
                            );
                          });
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(
                            Icons.zoom_in,
                            size: 14,
                            color: Colors.white38,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ValueListenableBuilder<int>(
                  valueListenable: widget.provider.playheadNotifier,
                  builder: (context, timeMs, _) {
                    return Text(
                      _formatTimeDisplay(timeMs),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    );
                  },
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'Total ${project.formattedDuration}',
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 11,
                      fontFamily: 'monospace',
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

  Widget _buildCollapsedLine(_TimelineOverlayItem item, double timelineWidth) {
    final width = ((item.durationMs / 1000.0) * _pixelsPerSecond)
        .clamp(40.0, math.max(40.0, timelineWidth))
        .toDouble();
    final maxLeft = math.max(0.0, timelineWidth - 40.0);
    final left = ((item.startMs / 1000.0) * _pixelsPerSecond).clamp(
      0.0,
      maxLeft,
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.provider.setActiveLayer(item.key),
      child: Container(
        height: 11,
        width: timelineWidth,
        alignment: Alignment.centerLeft,
        child: Container(
          margin: EdgeInsets.only(left: left),
          width: width,
          height: 3.5,
          decoration: BoxDecoration(
            color: item.color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }

  Widget _buildExpandedOverlayBar(
    _TimelineOverlayItem item,
    double timelineWidth,
  ) {
    final width = ((item.durationMs / 1000.0) * _pixelsPerSecond)
        .clamp(36.0, math.max(36.0, timelineWidth))
        .toDouble();
    final maxLeft = math.max(0.0, timelineWidth - width);
    final left = ((item.startMs / 1000.0) * _pixelsPerSecond).clamp(
      0.0,
      maxLeft,
    );
    final isLayerActive = widget.provider.activeLayerKey == item.key;
    final isDragging = _draggingOverlayKey == item.key;

    IconData icon = Icons.music_note_rounded;
    if (item.kind == 'text') icon = Icons.title_rounded;
    if (item.kind == 'sticker') icon = Icons.layers_rounded;

    return Positioned(
      left: left,
      top: 0,
      bottom: 0,
      width: width,
      child: GestureDetector(
        onTap: () {
          widget.provider.setActiveLayer(item.key);
        },
        onLongPressStart: (_) {
          HapticFeedback.mediumImpact();
          setState(() {
            _draggingOverlayKey = item.key;
            _dragOriginStartMs = item.startMs;
          });
        },
        onLongPressMoveUpdate: (details) {
          if (_draggingOverlayKey != item.key) return;
          final deltaMs =
              ((details.offsetFromOrigin.dx / _pixelsPerSecond) * 1000).round();
          widget.provider.moveOverlayLayer(
            item.key,
            _dragOriginStartMs + deltaMs,
          );
        },
        onLongPressEnd: (_) {
          if (_draggingOverlayKey == item.key) {
            widget.provider.moveOverlayLayer(
              item.key,
              item.startMs,
              save: true,
            );
            setState(() => _draggingOverlayKey = null);
          }
        },
        child: Container(
          decoration: BoxDecoration(
            color: isDragging
                ? item.color.withOpacity(0.38)
                : (isLayerActive
                      ? item.color.withOpacity(0.24)
                      : item.color.withOpacity(0.10)),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isDragging
                  ? Colors.white
                  : (isLayerActive ? item.color : item.color.withOpacity(0.45)),
              width: isDragging ? 2.0 : (isLayerActive ? 1.8 : 1.0),
            ),
            boxShadow: isDragging
                ? [BoxShadow(color: item.color.withOpacity(0.5), blurRadius: 8)]
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned.fill(
                left: isLayerActive ? 20 : 8,
                right: isLayerActive ? 20 : 8,
                child: Row(
                  children: [
                    Icon(icon, size: 13, color: item.color),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    if (item.kind == 'text' && isLayerActive)
                      InkWell(
                        onTap: () {
                          showDialog(
                            context: context,
                            builder: (_) => TextEditorDialog(
                              provider: widget.provider,
                              existingLayer: item.data,
                            ),
                          );
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(
                            Icons.edit_rounded,
                            size: 13,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    if (item.kind == 'audio') ...[
                      InkWell(
                        onTap: () =>
                            widget.provider.toggleMuteAudioTrack(item.data.id),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(
                            item.data.isMuted
                                ? Icons.volume_off_rounded
                                : Icons.volume_up_rounded,
                            size: 14,
                            color: item.data.isMuted
                                ? AppTheme.redPlayhead
                                : Colors.white,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => widget.provider.setActiveTool('music'),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(
                            Icons.swap_horiz_rounded,
                            size: 14,
                            color: AppTheme.cyan,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Keyframe diamond markers along the overlay bar (big, vertically centered)
              if (item.kind == 'sticker' || item.kind == 'text')
                for (final kf in item.data.keyframes)
                  Positioned(
                    left: ((kf.offsetMs / 1000.0) * _pixelsPerSecond).clamp(
                      8.0,
                      math.max(8.0, width - 20.0),
                    ),
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: IgnorePointer(
                        child: Transform.rotate(
                          angle: 0.785398,
                          child: Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              color: AppTheme.amberHandle,
                              border: Border.all(
                                color: Colors.black,
                                width: 1.2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

              // Left trim handle (<) when active
              if (isLayerActive)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 16,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (details) {
                      _trimDragStartGlobalX = details.globalPosition.dx;
                      _trimOriginStartMs = item.startMs;
                      _trimOriginDurationMs = item.durationMs;
                      _trimOriginEndMs = item.startMs + item.durationMs;
                      _trimLastStartMs = item.startMs;
                      _trimLastDurationMs = item.durationMs;
                      widget.provider.snapshotHistory();
                    },
                    onHorizontalDragUpdate: (details) {
                      final deltaMs = _trimDeltaMs(
                        details.globalPosition.dx - _trimDragStartGlobalX,
                      );
                      final newStart = (_trimOriginStartMs + deltaMs).clamp(
                        0,
                        _trimOriginEndMs - 400,
                      );
                      final newDur = _trimOriginEndMs - newStart;
                      _trimLastStartMs = newStart;
                      _trimLastDurationMs = newDur;
                      widget.provider.trimOverlayLayer(
                        item.key,
                        newStart,
                        newDur,
                      );
                    },
                    onHorizontalDragEnd: (_) {
                      widget.provider.trimOverlayLayer(
                        item.key,
                        _trimLastStartMs,
                        _trimLastDurationMs,
                        save: true,
                      );
                    },
                    onHorizontalDragCancel: () {
                      widget.provider.trimOverlayLayer(
                        item.key,
                        _trimLastStartMs,
                        _trimLastDurationMs,
                        save: true,
                      );
                    },
                    child: Container(
                      color: item.color,
                      child: const Center(
                        child: Icon(
                          Icons.chevron_left,
                          size: 14,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                ),

              // Right trim handle (>) when active
              if (isLayerActive)
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: 16,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (details) {
                      _trimDragStartGlobalX = details.globalPosition.dx;
                      _trimOriginStartMs = item.startMs;
                      _trimOriginDurationMs = item.durationMs;
                      _trimLastStartMs = item.startMs;
                      _trimLastDurationMs = item.durationMs;
                      widget.provider.snapshotHistory();
                    },
                    onHorizontalDragUpdate: (details) {
                      final deltaMs = _trimDeltaMs(
                        details.globalPosition.dx - _trimDragStartGlobalX,
                      );
                      final newDur = (_trimOriginDurationMs + deltaMs).clamp(
                        400,
                        600000,
                      );
                      _trimLastDurationMs = newDur;
                      widget.provider.trimOverlayLayer(
                        item.key,
                        _trimOriginStartMs,
                        newDur,
                      );
                    },
                    onHorizontalDragEnd: (_) {
                      widget.provider.trimOverlayLayer(
                        item.key,
                        _trimLastStartMs,
                        _trimLastDurationMs,
                        save: true,
                      );
                    },
                    onHorizontalDragCancel: () {
                      widget.provider.trimOverlayLayer(
                        item.key,
                        _trimLastStartMs,
                        _trimLastDurationMs,
                        save: true,
                      );
                    },
                    child: Container(
                      color: item.color,
                      child: const Center(
                        child: Icon(
                          Icons.chevron_right,
                          size: 14,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVideoTrack(dynamic project) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < project.clips.length; i++) ...[
          Transform.translate(
            offset: Offset(_leftTrimShiftClipIndex == i ? _leftTrimShiftPx : 0, 0),
            child: _buildClipBlock(i, project.clips[i]),
          ),
          if (i < project.clips.length - 1)
            _buildTransitionBadge(i, project.clips[i]),
        ],
      ],
    );
  }

  Widget _buildClipBlock(int index, dynamic clip) {
    final isSelected =
        widget.provider.activeLayerKey == null &&
        widget.provider.selectedAudioTrackId == null &&
        widget.provider.selectedClipIndex == index;
    final width = ((clip.effectiveDurationMs / 1000) * _pixelsPerSecond).clamp(
      55.0,
      1200.0,
    );

    return GestureDetector(
      onTap: () => widget.provider.selectClip(index),
      child: Container(
        width: width,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.surfaceCard : AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? AppTheme.primary : AppTheme.stroke,
            width: isSelected ? 2.5 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppTheme.primary.withOpacity(0.3),
                    blurRadius: 8,
                  ),
                ]
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Thumbnail Filmstrip pattern background
            Positioned.fill(
              child: ClipRect(
                child: Opacity(
                  opacity: 0.25,
                  child: OverflowBox(
                    alignment: Alignment.centerLeft,
                    maxWidth: double.infinity,
                    child: Row(
                      children: List.generate(
                        (width / 30).ceil(),
                        (_) => Container(
                          width: 28,
                          margin: const EdgeInsets.only(right: 2),
                          color: Colors.white12,
                          child: const Center(
                            child: Icon(
                              Icons.movie_outlined,
                              size: 14,
                              color: Colors.white30,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Keyframe diamond markers on main clip (big, vertically centered)
            for (final kf in clip.keyframes)
              Positioned(
                left: ((kf.offsetMs / 1000.0) * _pixelsPerSecond).clamp(
                  8.0,
                  math.max(8.0, width - 20.0),
                ),
                top: 0,
                bottom: 0,
                child: Center(
                  child: IgnorePointer(
                    child: Transform.rotate(
                      angle: 0.785398,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: AppTheme.amberHandle,
                          border: Border.all(color: Colors.black, width: 1.2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // Left yellow trim handle (Draggable with finger)
            if (isSelected)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 18,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (details) {
                    _trimDragStartGlobalX = details.globalPosition.dx;
                    _trimOriginTrimStartMs = clip.trimStartMs;
                    _trimOriginTrimEndMs = clip.trimEndMs;
                    _trimLastTrimStartMs = clip.trimStartMs;
                    _trimLastTrimEndMs = clip.trimEndMs;
                    widget.provider.snapshotHistory();
                  },
                  onHorizontalDragUpdate: (details) {
                    final speed = clip.speed == 0 ? 1.0 : clip.speed;
                    final deltaMs =
                        (_trimDeltaMs(
                              details.globalPosition.dx - _trimDragStartGlobalX,
                            ) *
                            speed)
                        .round();
                    final newTrimStart = (_trimOriginTrimStartMs + deltaMs)
                        .clamp(0, _trimOriginTrimEndMs - 300);
                    _trimLastTrimStartMs = newTrimStart;
                    setState(() {
                      _leftTrimShiftClipIndex = index;
                      _leftTrimShiftPx =
                          ((newTrimStart - _trimOriginTrimStartMs) /
                              speed /
                              1000) *
                          _pixelsPerSecond;
                    });
                    widget.provider.updateTrim(
                      index,
                      newTrimStart,
                      _trimOriginTrimEndMs,
                      save: false,
                      recordHistory: false,
                    );
                  },
                  onHorizontalDragEnd: (_) {
                    widget.provider.updateTrim(
                      index,
                      _trimLastTrimStartMs,
                      _trimOriginTrimEndMs,
                      save: true,
                      recordHistory: false,
                    );
                    setState(() {
                      _leftTrimShiftClipIndex = null;
                      _leftTrimShiftPx = 0;
                    });
                  },
                  onHorizontalDragCancel: () {
                    widget.provider.updateTrim(
                      index,
                      _trimLastTrimStartMs,
                      _trimOriginTrimEndMs,
                      save: true,
                      recordHistory: false,
                    );
                    setState(() {
                      _leftTrimShiftClipIndex = null;
                      _leftTrimShiftPx = 0;
                    });
                  },
                  child: Container(
                    decoration: const BoxDecoration(
                      color: AppTheme.amberHandle,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(8),
                        bottomLeft: Radius.circular(8),
                      ),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.chevron_left,
                        size: 16,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
              ),

            // Right yellow trim handle (Draggable with finger)
            if (isSelected)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 18,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (details) {
                    _trimDragStartGlobalX = details.globalPosition.dx;
                    _trimOriginTrimStartMs = clip.trimStartMs;
                    _trimOriginTrimEndMs = clip.trimEndMs;
                    _trimLastTrimStartMs = clip.trimStartMs;
                    _trimLastTrimEndMs = clip.trimEndMs;
                    widget.provider.snapshotHistory();
                  },
                  onHorizontalDragUpdate: (details) {
                    final speed = clip.speed == 0 ? 1.0 : clip.speed;
                    final deltaMs =
                        (_trimDeltaMs(
                              details.globalPosition.dx - _trimDragStartGlobalX,
                            ) *
                            speed)
                        .round();
                    final newTrimEnd = (_trimOriginTrimEndMs + deltaMs)
                        .clamp(_trimOriginTrimStartMs + 300, clip.durationMs)
                        .toInt();
                    _trimLastTrimEndMs = newTrimEnd;
                    widget.provider.updateTrim(
                      index,
                      _trimOriginTrimStartMs,
                      newTrimEnd,
                      save: false,
                      recordHistory: false,
                    );
                  },
                  onHorizontalDragEnd: (_) {
                    widget.provider.updateTrim(
                      index,
                      _trimOriginTrimStartMs,
                      _trimLastTrimEndMs,
                      save: true,
                      recordHistory: false,
                    );
                  },
                  onHorizontalDragCancel: () {
                    widget.provider.updateTrim(
                      index,
                      _trimOriginTrimStartMs,
                      _trimLastTrimEndMs,
                      save: true,
                      recordHistory: false,
                    );
                  },
                  child: Container(
                    decoration: const BoxDecoration(
                      color: AppTheme.amberHandle,
                      borderRadius: BorderRadius.only(
                        topRight: Radius.circular(8),
                        bottomRight: Radius.circular(8),
                      ),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.chevron_right,
                        size: 16,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
              ),

            // Clip details overlay
            Positioned(
              left: isSelected ? 22 : 8,
              top: 5,
              right: isSelected ? 22 : 8,
              child: Text(
                clip.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ),

            // Duration, speed & trim cue row
            Positioned(
              left: isSelected ? 22 : 8,
              right: isSelected ? 22 : 8,
              bottom: 5,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '${(clip.effectiveDurationMs / 1000).toStringAsFixed(1)}s',
                      style: const TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.cyan,
                      ),
                    ),
                  ),
                  if (clip.speed != 1.0) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withOpacity(0.4),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${clip.speed}x',
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransitionBadge(int index, dynamic clip) {
    final hasTransition = clip.transition != VideoTransitionType.none;
    return Center(
      child: GestureDetector(
        onTap: () {
          widget.provider.selectClip(index);
          widget.provider.setActiveTool('transition');
        },
        child: Container(
          width: 18,
          height: 18,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: hasTransition ? AppTheme.primary : Colors.white,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: hasTransition ? AppTheme.primaryLight : Colors.black26,
              width: 1,
            ),
          ),
          child: Icon(
            hasTransition ? clip.transition.icon : Icons.linear_scale_rounded,
            size: 11,
            color: hasTransition ? Colors.white : Colors.black87,
          ),
        ),
      ),
    );
  }

  String _formatTimeDisplay(int ms) {
    final totalSec = ms / 1000;
    final mins = (totalSec ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSec % 60).toStringAsFixed(1).padLeft(4, '0');
    return '$mins:$secs';
  }
}
