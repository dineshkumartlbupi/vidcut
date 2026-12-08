import 'package:flutter/material.dart';
import '../core/constants.dart';
import '../state/editor_provider.dart';
import '../core/theme.dart';

class CanvasRatioSheet extends StatelessWidget {
  final EditorProvider provider;

  const CanvasRatioSheet({super.key, required this.provider});

  @override
  Widget build(BuildContext context) {
    final currentRatio = provider.currentProject?.aspectRatio ?? AspectRatioPreset.ratio9_16;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        border: Border(top: BorderSide(color: AppTheme.stroke)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.aspect_ratio_rounded, size: 17, color: AppTheme.cyan),
                  SizedBox(width: 7),
                  Text(
                    'Canvas & Aspect Ratio',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20, color: Colors.white70),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => provider.setActiveTool('none'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 76,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: AspectRatioPreset.values.length,
              itemBuilder: (context, index) {
                final preset = AspectRatioPreset.values[index];
                final isSelected = preset == currentRatio;

                return GestureDetector(
                  onTap: () {
                    provider.setAspectRatio(preset);
                  },
                  child: Container(
                    width: 76,
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: isSelected ? AppTheme.primary.withOpacity(0.2) : AppTheme.surfaceCard,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected ? AppTheme.primary : AppTheme.stroke,
                        width: isSelected ? 1.8 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(preset.icon, size: 20, color: isSelected ? AppTheme.primaryLight : Colors.white70),
                        const SizedBox(height: 4),
                        Text(
                          preset.name,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: isSelected ? Colors.white : AppTheme.textSecondary,
                          ),
                        ),
                        Text(
                          preset.subtitle.split(' ').first,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 8.5, color: AppTheme.textMuted),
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
