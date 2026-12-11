class OverlayKeyframe {
  final int offsetMs;
  double xPercent;
  double yPercent;
  double scale;
  double rotation;

  OverlayKeyframe({
    required this.offsetMs,
    required this.xPercent,
    required this.yPercent,
    this.scale = 1.0,
    this.rotation = 0.0,
  });

  OverlayKeyframe copyWith({
    int? offsetMs,
    double? xPercent,
    double? yPercent,
    double? scale,
    double? rotation,
  }) {
    return OverlayKeyframe(
      offsetMs: offsetMs ?? this.offsetMs,
      xPercent: xPercent ?? this.xPercent,
      yPercent: yPercent ?? this.yPercent,
      scale: scale ?? this.scale,
      rotation: rotation ?? this.rotation,
    );
  }

  Map<String, dynamic> toJson() => {
    'offsetMs': offsetMs,
    'xPercent': xPercent,
    'yPercent': yPercent,
    'scale': scale,
    'rotation': rotation,
  };

  factory OverlayKeyframe.fromJson(Map<String, dynamic> json) {
    return OverlayKeyframe(
      offsetMs: (json['offsetMs'] as num?)?.toInt() ?? 0,
      xPercent: (json['xPercent'] as num?)?.toDouble() ?? 0.5,
      yPercent: (json['yPercent'] as num?)?.toDouble() ?? 0.5,
      scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
      rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
    );
  }

  static OverlayKeyframe? interpolate(List<OverlayKeyframe> keyframes, int offsetMs) {
    if (keyframes.isEmpty) return null;
    if (keyframes.length == 1) return keyframes.first;

    final sorted = List<OverlayKeyframe>.from(keyframes)
      ..sort((a, b) => a.offsetMs.compareTo(b.offsetMs));

    if (offsetMs <= sorted.first.offsetMs) return sorted.first;
    if (offsetMs >= sorted.last.offsetMs) return sorted.last;

    for (int i = 0; i < sorted.length - 1; i++) {
      final a = sorted[i];
      final b = sorted[i + 1];
      if (offsetMs >= a.offsetMs && offsetMs <= b.offsetMs) {
        final span = b.offsetMs - a.offsetMs;
        if (span <= 0) return b;
        final t = (offsetMs - a.offsetMs) / span;
        return OverlayKeyframe(
          offsetMs: offsetMs,
          xPercent: a.xPercent + (b.xPercent - a.xPercent) * t,
          yPercent: a.yPercent + (b.yPercent - a.yPercent) * t,
          scale: a.scale + (b.scale - a.scale) * t,
          rotation: a.rotation + (b.rotation - a.rotation) * t,
        );
      }
    }
    return sorted.last;
  }
}
