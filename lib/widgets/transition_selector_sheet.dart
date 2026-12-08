import 'package:flutter/material.dart';
import '../core/constants.dart';
import '../state/editor_provider.dart';
import '../core/theme.dart';

class TransitionSelectorSheet extends StatelessWidget {
  final EditorProvider provider;

  const TransitionSelectorSheet({super.key, required this.provider});

  @override
  Widget build(BuildContext context) {
    final selectedClip = provider.selectedClip;
    final currentTransition = selectedClip?.transition ?? VideoTransitionType.none;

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
                  Icon(Icons.auto_awesome_motion_rounded, size: 17, color: AppTheme.cyan),
                  SizedBox(width: 7),
                  Text(
                    'Transitions',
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

          // Horizontal Transition Cards
          SizedBox(
            height: 72,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: VideoTransitionType.values.length,
              itemBuilder: (context, index) {
                final transition = VideoTransitionType.values[index];
                final isSelected = transition == currentTransition;

                return GestureDetector(
                  onTap: () {
                    provider.setTransition(provider.selectedClipIndex, transition);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Row(
                          children: [
                            Icon(transition.icon, color: AppTheme.cyan, size: 16),
                            const SizedBox(width: 8),
                            Text('Applied "${transition.name}" transition'),
                          ],
                        ),
                        duration: const Duration(milliseconds: 1000),
                        backgroundColor: AppTheme.surfaceCard,
                      ),
                    );
                  },
                  child: Container(
                    width: 72,
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: isSelected ? AppTheme.primary.withOpacity(0.25) : AppTheme.surfaceCard,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected ? AppTheme.primary : AppTheme.stroke,
                        width: isSelected ? 1.8 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          transition.icon,
                          size: 20,
                          color: isSelected ? AppTheme.primaryLight : Colors.white70,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          transition.name,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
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

          const SizedBox(height: 10),

          // Action: Apply To All Clips
          SizedBox(
            width: double.infinity,
            height: 34,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.done_all_rounded, size: 15),
              label: const Text('Apply to All Clips', style: TextStyle(fontSize: 11.5)),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.cyan,
                side: const BorderSide(color: AppTheme.cyan),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () {
                provider.setTransitionToAll(currentTransition);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Applied "${currentTransition.name}" to all clips!'),
                    backgroundColor: AppTheme.primary,
                    duration: const Duration(milliseconds: 1200),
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
