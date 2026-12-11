import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../core/theme.dart';
import '../models/text_layer.dart';
import '../state/editor_provider.dart';
import '../widgets/video_player_viewport.dart';

class TextAddScreen extends StatefulWidget {
  final EditorProvider provider;
  const TextAddScreen({super.key, required this.provider});

  @override
  State<TextAddScreen> createState() => _TextAddScreenState();
}

class _TextAddScreenState extends State<TextAddScreen> {
  late final TextLayer _layer;
  late final TextEditingController _text;
  final FocusNode _textFocus = FocusNode();
  bool _saved = false;
  bool _discarded = false;

  static const palette = [
    Colors.white,
    Colors.black,
    Color(0xFFEF4444),
    Color(0xFFF97316),
    Color(0xFFFACC15),
    Color(0xFF84CC16),
    Color(0xFF10B981),
    Color(0xFF06B6D4),
    Color(0xFF3B82F6),
    Color(0xFF6366F1),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
    Color(0xFFF43F5E),
    Color(0xFF78350F),
    Color(0xFF334155),
    Color(0xFFF8FAFC),
    Color(0xFF64748B),
    Color(0xFFCBD5E1),
    Color(0xFF14B8A6),
    Color(0xFFA855F7),
  ];

  @override
  void initState() {
    super.initState();
    _layer = TextLayer(
      id: const Uuid().v4(),
      text: '',
      hasBackground: true,
      startOnTimelineMs: widget.provider.currentTimeMs,
    );
    _text = TextEditingController();
    widget.provider.addTextLayer(_layer);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _textFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _textFocus.dispose();
    if (!_saved && !_discarded) widget.provider.removeTextLayer(_layer.id);
    super.dispose();
  }

  void _update(VoidCallback change) {
    setState(change);
    widget.provider.updateTextLayer(_layer);
  }

  void _apply() {
    if (_layer.text.trim().isEmpty) return;
    _saved = true;
    Navigator.pop(context);
  }

  void _discard() {
    if (_saved) return;
    _discarded = true;
    widget.provider.removeTextLayer(_layer.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        leading: IconButton(
          onPressed: _discard,
          icon: const Icon(Icons.close_rounded),
        ),
        title: const Text('Add Text'),
        actions: [
          TextButton(
            onPressed: _apply,
            child: const Text(
              'APPLY',
              style: TextStyle(
                color: AppTheme.primaryLight,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: widget.provider,
        builder: (context, _) {
          final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
          final previewHeight = math.min(
            520.0,
            math.max(330.0, MediaQuery.sizeOf(context).height * .42),
          );
          return Column(
            children: [
              SizedBox(
                height: previewHeight,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                  child: VideoPlayerViewport(
                    provider: widget.provider,
                    fillBounds: true,
                  ),
                ),
              ),
              _buildControls(keyboardOpen: keyboardOpen),
            ],
          );
        },
      ),
    );
  }

  Widget _buildControls({required bool keyboardOpen}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceElevated,
        border: Border(top: BorderSide(color: AppTheme.stroke)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _text,
              focusNode: _textFocus,
              autofocus: false,
              style: const TextStyle(color: Colors.white, fontSize: 15),
              onChanged: (value) => _update(() => _layer.text = value),
              decoration: InputDecoration(
                hintText: 'Type text here',
                hintStyle: const TextStyle(color: AppTheme.textMuted),
                filled: true,
                fillColor: AppTheme.surfaceCard,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            Row(
              children: [
                const Icon(
                  Icons.format_size_rounded,
                  size: 17,
                  color: AppTheme.textSecondary,
                ),
                Expanded(
                  child: Slider(
                    value: _layer.fontSize,
                    min: 14,
                    max: 54,
                    divisions: 20,
                    onChanged: (value) =>
                        _update(() => _layer.fontSize = value),
                  ),
                ),
                Text(
                  '${_layer.fontSize.toInt()} px',
                  style: const TextStyle(
                    color: AppTheme.cyan,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: _toggle(
                    'Bold',
                    _layer.isBold,
                    (value) => _update(() => _layer.isBold = value),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _toggle(
                    'Italic',
                    _layer.isItalic,
                    (value) => _update(() => _layer.isItalic = value),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _toggle(
                    'Badge',
                    _layer.hasBackground,
                    (value) => _update(() => _layer.hasBackground = value),
                    cyan: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: palette
                  .map(
                    (color) => GestureDetector(
                      onTap: () => _update(() => _layer.color = color),
                      child: Container(
                        width: 27,
                        height: 27,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color == _layer.color
                                ? Colors.white
                                : Colors.white24,
                            width: color == _layer.color ? 2 : 1,
                          ),
                        ),
                        child: color == _layer.color
                            ? Icon(
                                Icons.check,
                                size: 14,
                                color: color.computeLuminance() > .5
                                    ? Colors.black
                                    : Colors.white,
                              )
                            : null,
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKeyboardControls() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceElevated,
        border: Border(top: BorderSide(color: AppTheme.stroke)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _text,
            focusNode: _textFocus,
            autofocus: false,
            style: const TextStyle(color: Colors.white, fontSize: 15),
            onChanged: (value) => _update(() => _layer.text = value),
            decoration: InputDecoration(
              hintText: 'Type text here',
              hintStyle: const TextStyle(color: AppTheme.textMuted),
              filled: true,
              fillColor: AppTheme.surfaceCard,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                const Icon(
                  Icons.close_rounded,
                  color: Colors.white70,
                  size: 27,
                ),
                const Icon(
                  Icons.keyboard_rounded,
                  color: AppTheme.primaryLight,
                  size: 27,
                ),
                const Icon(
                  Icons.text_fields_rounded,
                  color: Colors.white,
                  size: 27,
                ),
                const Icon(
                  Icons.palette_rounded,
                  color: Colors.white,
                  size: 27,
                ),
                const Icon(
                  Icons.auto_awesome_rounded,
                  color: Colors.white,
                  size: 27,
                ),
                const Icon(Icons.tune_rounded, color: Colors.white, size: 27),
                IconButton(
                  onPressed: _apply,
                  icon: const Icon(
                    Icons.check_rounded,
                    color: AppTheme.primaryLight,
                    size: 30,
                  ),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _toggle(
    String label,
    bool selected,
    ValueChanged<bool> onChanged, {
    bool cyan = false,
  }) => InkWell(
    onTap: () => onChanged(!selected),
    borderRadius: BorderRadius.circular(8),
    child: Container(
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected
            ? (cyan ? AppTheme.cyan : AppTheme.primary)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: selected
              ? (cyan ? AppTheme.cyan : AppTheme.primary)
              : AppTheme.strokeLight,
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
