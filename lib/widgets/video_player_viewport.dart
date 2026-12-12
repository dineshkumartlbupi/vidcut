import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../state/editor_provider.dart';
import '../models/filter_preset.dart';
import '../models/sticker_layer.dart';
import '../models/keyframe.dart';
import '../core/theme.dart';

class VideoPlayerViewport extends StatelessWidget {
  final EditorProvider provider;
  final bool fillBounds;

  const VideoPlayerViewport({
    super.key,
    required this.provider,
    this.fillBounds = false,
  });

  @override
  Widget build(BuildContext context) {
    final project = provider.currentProject;
    if (project == null) {
      return const Center(child: Text('No project loaded'));
    }

    final clip = provider.selectedClip;
    final ratio = project.aspectRatio.ratio;

    // Resolve color filter matrix
    final filterId = clip?.filterId ?? 'none';
    final filter = FilterPreset.all.firstWhere(
      (f) => f.id == filterId,
      orElse: () => FilterPreset.none,
    );

    final canvas = Container(
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.stroke, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.5),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final canvasW = constraints.maxWidth;
          final canvasH = constraints.maxHeight;

          return Stack(
            fit: StackFit.expand,
            children: [
              // 1. Video or Fallback Thumbnail Canvas with Live Filter Matrix
              //    (Main clip keyframe transform: scale / pan / rotation interpolated per frame)
              ValueListenableBuilder<int>(
                valueListenable: provider.playheadNotifier,
                builder: (context, timeMs, _) {
                  var scale = clip?.transformScale ?? 1.0;
                  var dx = clip?.transformOffsetX ?? 0.0;
                  var dy = clip?.transformOffsetY ?? 0.0;
                  double? rotationRadians;
                  if (clip != null && clip.keyframes.isNotEmpty) {
                    var clipStart = 0;
                    for (final c in project.clips) {
                      if (c.id == clip.id) break;
                      clipStart += c.effectiveDurationMs;
                    }
                    final offset = (timeMs - clipStart).clamp(
                      0,
                      clip.effectiveDurationMs,
                    );
                    final kf = OverlayKeyframe.interpolate(
                      clip.keyframes,
                      offset,
                    );
                    if (kf != null) {
                      scale = kf.scale;
                      dx = kf.xPercent;
                      dy = kf.yPercent;
                      rotationRadians = kf.rotation;
                    }
                  }
                  return Transform.translate(
                    offset: Offset(dx * canvasW, dy * canvasH),
                    child: Transform.scale(
                      scale: scale,
                      child: ColorFiltered(
                        colorFilter: ColorFilter.matrix(filter.matrix),
                        child: _buildVideoContent(
                          clip,
                          rotationRadians: rotationRadians,
                        ),
                      ),
                    ),
                  );
                },
              ),

              // 2. Background Tap (Deselects active PIP/overlay first, otherwise Play/Pause)
              //    + Pinch/Drag to transform main content (auto-records keyframe when present)
              Positioned.fill(
                child: _MainContentGestureDetector(
                  provider: provider,
                  canvasWidth: canvasW,
                  canvasHeight: canvasH,
                ),
              ),

              // 3. Active Text Layers + 4. Active Sticker/PIP Overlays (60fps Keyframe-animated)
              ValueListenableBuilder<int>(
                valueListenable: provider.playheadNotifier,
                builder: (context, timeMs, _) {
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      // Text Layers
                      ...project.textLayers.map((textLayer) {
                        final isActive =
                            timeMs >= textLayer.startOnTimelineMs &&
                            timeMs <=
                                (textLayer.startOnTimelineMs +
                                    textLayer.durationMs);
                        if (!isActive) return const SizedBox.shrink();

                        final offsetMs = (timeMs - textLayer.startOnTimelineMs)
                            .clamp(0, textLayer.durationMs);
                        final kf = OverlayKeyframe.interpolate(
                          textLayer.keyframes,
                          offsetMs,
                        );
                        final xPct = kf?.xPercent ?? textLayer.xPercent;
                        final yPct = kf?.yPercent ?? textLayer.yPercent;

                        return Positioned(
                          left: (xPct * canvasW).clamp(
                            8.0,
                            (canvasW - 60).clamp(8.0, canvasW),
                          ),
                          top: (yPct * canvasH).clamp(
                            8.0,
                            (canvasH - 36).clamp(8.0, canvasH),
                          ),
                          child: GestureDetector(
                            onTap: () =>
                                provider.setActiveLayer('text_${textLayer.id}'),
                            onPanUpdate: (details) {
                              textLayer.xPercent =
                                  (textLayer.xPercent +
                                          details.delta.dx / canvasW)
                                      .clamp(0.05, 0.92);
                              textLayer.yPercent =
                                  (textLayer.yPercent +
                                          details.delta.dy / canvasH)
                                      .clamp(0.05, 0.92);
                              provider.recordAutoKeyframeIfPresent(
                                'text_${textLayer.id}',
                              );
                            },
                            onPanEnd: (_) => provider.saveCurrentProject(),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: textLayer.hasBackground
                                    ? textLayer.backgroundColor
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color:
                                      provider.activeLayerKey ==
                                          'text_${textLayer.id}'
                                      ? AppTheme.amberHandle
                                      : Colors.white24,
                                  width:
                                      provider.activeLayerKey ==
                                          'text_${textLayer.id}'
                                      ? 1.5
                                      : 1,
                                ),
                              ),
                              child: Text(
                                textLayer.text,
                                style: TextStyle(
                                  color: textLayer.color,
                                  fontSize: textLayer.fontSize * 0.7,
                                  fontWeight: textLayer.isBold
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  fontStyle: textLayer.isItalic
                                      ? FontStyle.italic
                                      : FontStyle.normal,
                                  shadows: const [
                                    Shadow(
                                      color: Colors.black,
                                      blurRadius: 4,
                                      offset: Offset(1, 1),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),

                      // Sticker & PIP Overlays
                      ...project.stickerLayers.map((sticker) {
                        final isActive =
                            timeMs >= sticker.startOnTimelineMs &&
                            timeMs <=
                                (sticker.startOnTimelineMs +
                                    sticker.durationMs);
                        if (!isActive) return const SizedBox.shrink();

                        return _InteractivePipOverlay(
                          key: ValueKey('pip_${sticker.id}'),
                          sticker: sticker,
                          provider: provider,
                          canvasWidth: canvasW,
                          canvasHeight: canvasH,
                          currentTimeMs: timeMs,
                        );
                      }),
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );

    if (fillBounds) return SizedBox.expand(child: canvas);
    return Center(
      child: AspectRatio(aspectRatio: ratio, child: canvas),
    );
  }

  Widget _buildVideoContent(dynamic clip, {double? rotationRadians}) {
    // 1. Photo / Image Slide Clip
    if (clip != null && clip.isImage) {
      Widget imageWidget;
      if (clip.isRemote) {
        imageWidget = CachedNetworkImage(
          imageUrl: clip.path,
          fit: BoxFit.cover,
          placeholder: (_, __) => Container(
            color: AppTheme.surfaceCard,
            child: const Center(
              child: CircularProgressIndicator(
                color: AppTheme.primary,
                strokeWidth: 2,
              ),
            ),
          ),
          errorWidget: (_, __, ___) => Container(
            color: AppTheme.surfaceCard,
            child: const Center(
              child: Icon(
                Icons.image_outlined,
                color: Colors.white38,
                size: 48,
              ),
            ),
          ),
        );
      } else {
        imageWidget = Image.file(
          File(clip.path),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            color: AppTheme.surfaceCard,
            child: const Center(
              child: Icon(
                Icons.image_outlined,
                color: Colors.white38,
                size: 48,
              ),
            ),
          ),
        );
      }

      return Transform.rotate(
        angle:
            rotationRadians ??
            (clip?.rotationDegrees ?? 0) * (3.1415926535 / 180),
        child: Transform.flip(
          flipX: clip?.isFlippedHorizontally ?? false,
          child: SizedBox.expand(child: imageWidget),
        ),
      );
    }

    // 2. Video Player Content
    if (provider.videoController != null &&
        provider.videoController!.value.isInitialized) {
      return Transform.rotate(
        angle:
            rotationRadians ??
            (clip?.rotationDegrees ?? 0) * (3.1415926535 / 180),
        child: Transform.flip(
          flipX: clip?.isFlippedHorizontally ?? false,
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: provider.videoController!.value.size.width,
              height: provider.videoController!.value.size.height,
              child: VideoPlayer(provider.videoController!),
            ),
          ),
        ),
      );
    }

    if (clip != null && clip.thumbnailUrl.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: clip.thumbnailUrl,
        fit: BoxFit.cover,
        placeholder: (_, __) => Container(
          color: AppTheme.surfaceCard,
          child: const Center(
            child: CircularProgressIndicator(
              color: AppTheme.primary,
              strokeWidth: 2,
            ),
          ),
        ),
        errorWidget: (_, __, ___) => Container(
          color: AppTheme.surfaceCard,
          child: const Center(
            child: Icon(
              Icons.videocam_outlined,
              color: Colors.white38,
              size: 48,
            ),
          ),
        ),
      );
    }

    return Container(
      color: AppTheme.surfaceCard,
      child: const Center(
        child: Icon(Icons.movie_outlined, color: Colors.white24, size: 48),
      ),
    );
  }
}

class _InteractivePipOverlay extends StatefulWidget {
  final StickerLayer sticker;
  final EditorProvider provider;
  final double canvasWidth;
  final double canvasHeight;
  final int currentTimeMs;

  const _InteractivePipOverlay({
    super.key,
    required this.sticker,
    required this.provider,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.currentTimeMs,
  });

  @override
  State<_InteractivePipOverlay> createState() => _InteractivePipOverlayState();
}

class _InteractivePipOverlayState extends State<_InteractivePipOverlay> {
  final GlobalKey _boxKey = GlobalKey();
  Offset _transformCenter = Offset.zero;
  double _startDist = 1.0;
  double _startAngle = 0.0;
  double _startScale = 1.0;
  double _startRotation = 0.0;

  @override
  Widget build(BuildContext context) {
    final sticker = widget.sticker;
    final provider = widget.provider;
    final isSelected = provider.activeLayerKey == 'sticker_${sticker.id}';

    final lower = (sticker.content as String).toLowerCase();
    final isVideoFile =
        lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.avi') ||
        lower.endsWith('.3gp') ||
        lower.endsWith('.webm');
    final isImagePath =
        !isVideoFile &&
        (sticker.content.startsWith('/') ||
            sticker.content.startsWith('file://') ||
            lower.endsWith('.jpg') ||
            lower.endsWith('.jpeg') ||
            lower.endsWith('.png') ||
            lower.endsWith('.webp') ||
            lower.endsWith('.heic'));

    final offsetMs = (widget.currentTimeMs - sticker.startOnTimelineMs).clamp(
      0,
      sticker.durationMs,
    );
    final kf = OverlayKeyframe.interpolate(sticker.keyframes, offsetMs);
    final curX = kf?.xPercent ?? sticker.xPercent;
    final curY = kf?.yPercent ?? sticker.yPercent;
    final curScale = kf?.scale ?? sticker.scale;
    final curRot = kf?.rotation ?? sticker.rotation;

    final left = (curX * widget.canvasWidth).clamp(
      0.0,
      (widget.canvasWidth - 40).clamp(0.0, widget.canvasWidth),
    );
    final top = (curY * widget.canvasHeight).clamp(
      0.0,
      (widget.canvasHeight - 40).clamp(0.0, widget.canvasHeight),
    );

    return Positioned(
      left: left,
      top: top,
      child: Transform.rotate(
        angle: curRot,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Main draggable PIP / Sticker body
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => provider.setActiveLayer('sticker_${sticker.id}'),
              onPanStart: (_) {
                if (!isSelected) {
                  provider.setActiveLayer('sticker_${sticker.id}');
                }
              },
              onPanUpdate: (details) {
                setState(() {
                  sticker.xPercent =
                      (curX + details.delta.dx / widget.canvasWidth).clamp(
                        0.0,
                        0.92,
                      );
                  sticker.yPercent =
                      (curY + details.delta.dy / widget.canvasHeight).clamp(
                        0.0,
                        0.92,
                      );
                  sticker.scale = curScale;
                  sticker.rotation = curRot;
                  provider.recordAutoKeyframeIfPresent('sticker_${sticker.id}');
                });
              },
              onPanEnd: (_) => provider.saveCurrentProject(),
              child: Container(
                key: _boxKey,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: isSelected
                      ? Border.all(color: Colors.white, width: 1.6)
                      : null,
                ),
                child: (isImagePath || isVideoFile)
                    ? Container(
                        constraints: BoxConstraints(
                          maxWidth: 165 * curScale,
                          maxHeight: 220 * curScale,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(7),
                          child: isVideoFile
                              ? _PipVideoOverlay(
                                  filePath: sticker.content,
                                  isPlaying: provider.isPlaying,
                                  isMuted: sticker.isMuted,
                                )
                              : Image.file(
                                  File(sticker.content),
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 90,
                                    height: 90,
                                    color: Colors.black54,
                                    child: const Icon(
                                      Icons.broken_image_rounded,
                                      color: Colors.white54,
                                      size: 30,
                                    ),
                                  ),
                                ),
                        ),
                      )
                    : Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: AppTheme.primary,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          sticker.content,
                          style: TextStyle(
                            fontSize: 16 * curScale,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
              ),
            ),

            // Top-Left Delete ('X') handle when active
            if (isSelected)
              Positioned(
                top: -10,
                left: -10,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => provider.removeStickerLayer(sticker.id),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceElevated,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.2),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),

            // Top-Right Keyframe ('+Key') handle when active — toggles keyframe on this PIP
            if (isSelected)
              Positioned(
                top: -11,
                right: -11,
                child: ValueListenableBuilder<int>(
                  valueListenable: provider.playheadNotifier,
                  builder: (context, _, __) {
                    final hasKf = provider.hasKeyframeAtPlayhead;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        provider.setActiveLayer('sticker_${sticker.id}');
                        provider.toggleKeyframeAtPlayhead();
                      },
                      child: Container(
                        width: 27,
                        height: 27,
                        decoration: BoxDecoration(
                          color: hasKf
                              ? AppTheme.amberHandle
                              : AppTheme.surfaceElevated,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.2),
                        ),
                        child: Icon(
                          hasKf
                              ? Icons.diamond_rounded
                              : Icons.diamond_outlined,
                          size: 14,
                          color: hasKf ? Colors.black : AppTheme.amberHandle,
                        ),
                      ),
                    );
                  },
                ),
              ),

            // Bottom-Right Stretch (Resize + Rotate) handle when active
            if (isSelected)
              Positioned(
                bottom: -10,
                right: -10,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (details) {
                    final box =
                        _boxKey.currentContext?.findRenderObject()
                            as RenderBox?;
                    if (box != null) {
                      _transformCenter = box.localToGlobal(
                        box.size.center(Offset.zero),
                      );
                    } else {
                      _transformCenter =
                          details.globalPosition - const Offset(50, 50);
                    }
                    final vec = details.globalPosition - _transformCenter;
                    _startDist = vec.distance.clamp(10.0, 2000.0);
                    _startAngle = vec.direction;
                    _startScale = curScale;
                    _startRotation = curRot;
                  },
                  onPanUpdate: (details) {
                    final vec = details.globalPosition - _transformCenter;
                    final curDist = vec.distance.clamp(10.0, 2000.0);
                    final curAngle = vec.direction;
                    setState(() {
                      sticker.xPercent = curX;
                      sticker.yPercent = curY;
                      sticker.scale = (_startScale * (curDist / _startDist))
                          .clamp(0.35, 3.5);
                      sticker.rotation =
                          _startRotation + (curAngle - _startAngle);
                      provider.recordAutoKeyframeIfPresent(
                        'sticker_${sticker.id}',
                      );
                    });
                  },
                  onPanEnd: (_) => provider.saveCurrentProject(),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: AppTheme.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.2),
                    ),
                    child: const Icon(
                      Icons.open_in_full_rounded,
                      size: 12,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PipVideoOverlay extends StatefulWidget {
  final String filePath;
  final bool isPlaying;
  final bool isMuted;

  const _PipVideoOverlay({
    required this.filePath,
    required this.isPlaying,
    required this.isMuted,
  });

  @override
  State<_PipVideoOverlay> createState() => _PipVideoOverlayState();
}

class _PipVideoOverlayState extends State<_PipVideoOverlay> {
  VideoPlayerController? _controller;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  Future<void> _initController() async {
    final ctrl = VideoPlayerController.file(
      File(widget.filePath),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controller = ctrl;
    try {
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.setVolume(widget.isMuted ? 0.0 : 1.0);
      if (widget.isPlaying) {
        await ctrl.play();
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant _PipVideoOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filePath != widget.filePath) {
      _controller?.dispose();
      _initController();
    } else if (_controller != null && _controller!.value.isInitialized) {
      if (oldWidget.isMuted != widget.isMuted) {
        _controller!.setVolume(widget.isMuted ? 0.0 : 1.0);
      }
      if (widget.isPlaying && !_controller!.value.isPlaying) {
        _controller!.play();
      } else if (!widget.isPlaying && _controller!.value.isPlaying) {
        _controller!.pause();
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) {
      return const SizedBox(
        width: 100,
        height: 100,
        child: Center(
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppTheme.cyan,
          ),
        ),
      );
    }
    return AspectRatio(
      aspectRatio: ctrl.value.aspectRatio,
      child: VideoPlayer(ctrl),
    );
  }
}

class _MainContentGestureDetector extends StatefulWidget {
  final EditorProvider provider;
  final double canvasWidth;
  final double canvasHeight;

  const _MainContentGestureDetector({
    required this.provider,
    required this.canvasWidth,
    required this.canvasHeight,
  });

  @override
  State<_MainContentGestureDetector> createState() =>
      _MainContentGestureDetectorState();
}

class _MainContentGestureDetectorState
    extends State<_MainContentGestureDetector> {
  double _startScale = 1.0;
  double _startOffsetX = 0.0;
  double _startOffsetY = 0.0;
  int _startRotationDegrees = 0;
  Offset _startFocalPoint = Offset.zero;

  bool get _canTransformMain {
    final p = widget.provider;
    return p.activeLayerKey == null && p.selectedClip != null;
  }

  @override
  Widget build(BuildContext context) {
    final provider = widget.provider;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        if (provider.activeLayerKey != null) {
          provider.setActiveLayer(null);
        } else {
          provider.togglePlay();
        }
      },
      onScaleStart: (details) {
        final clip = provider.selectedClip;
        if (clip == null) return;
        _startScale = clip.transformScale;
        _startOffsetX = clip.transformOffsetX;
        _startOffsetY = clip.transformOffsetY;
        _startRotationDegrees = clip.rotationDegrees;
        _startFocalPoint = details.focalPoint;
      },
      onScaleUpdate: (details) {
        if (!_canTransformMain) return;
        final clip = provider.selectedClip;
        if (clip == null) return;
        setState(() {
          clip.transformScale = (_startScale * details.scale).clamp(0.35, 4.0);
          if (widget.canvasWidth > 0) {
            clip.transformOffsetX =
                (_startOffsetX +
                        (details.focalPoint.dx - _startFocalPoint.dx) /
                            widget.canvasWidth)
                    .clamp(-0.9, 0.9);
          }
          if (widget.canvasHeight > 0) {
            clip.transformOffsetY =
                (_startOffsetY +
                        (details.focalPoint.dy - _startFocalPoint.dy) /
                            widget.canvasHeight)
                    .clamp(-0.9, 0.9);
          }
          clip.rotationDegrees =
              (_startRotationDegrees + details.rotation * 57.2957795).round();
          provider.recordAutoKeyframeIfPresent('clip_${clip.id}');
        });
      },
      onScaleEnd: (_) => provider.saveCurrentProject(),
    );
  }
}
