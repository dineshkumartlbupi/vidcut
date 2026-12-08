import 'package:flutter/material.dart';
import '../state/editor_provider.dart';
import '../core/theme.dart';

class SpeedSelectorSheet extends StatefulWidget {
  final EditorProvider provider;

  const SpeedSelectorSheet({super.key, required this.provider});

  @override
  State<SpeedSelectorSheet> createState() => _SpeedSelectorSheetState();
}

class _SpeedSelectorSheetState extends State<SpeedSelectorSheet> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  static const List<Map<String, dynamic>> velocityCurves = [
    {
      'id': 'montage',
      'name': 'Montage',
      'speed': 1.5,
      'desc': 'Fast -> Slow-Mo -> Fast',
      'icon': Icons.trending_up,
      'badge': 'VIRAL',
    },
    {
      'id': 'hero',
      'name': 'Hero Climax',
      'speed': 0.25,
      'desc': 'Normal into dramatic slow drop',
      'icon': Icons.flash_on,
      'badge': 'ACTION',
    },
    {
      'id': 'bullet',
      'name': 'Bullet Time',
      'speed': 0.35,
      'desc': 'Smooth deceleration glide',
      'icon': Icons.slow_motion_video_rounded,
      'badge': 'CINEMA',
    },
    {
      'id': 'flash',
      'name': 'Flash Surge',
      'speed': 3.0,
      'desc': 'Ultra fast rush into 1x',
      'icon': Icons.electric_bolt_rounded,
      'badge': 'HYPER',
    },
    {
      'id': 'flow',
      'name': 'Smooth Flow',
      'speed': 1.25,
      'desc': 'Vlog pace & rhythmic beat',
      'icon': Icons.waves_rounded,
      'badge': 'VLOG',
    },
  ];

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
    final currentSpeed = (clip?.speed ?? 1.0).clamp(0.25, 4.0);

    String speedTag = 'Normal';
    if (currentSpeed < 0.95) {
      speedTag = 'Slow-Mo';
    } else if (currentSpeed > 1.05) {
      speedTag = 'Fast';
    }

    return Container(
      height: 245,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        border: Border(top: BorderSide(color: AppTheme.stroke)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Row(
                  children: [
                    Icon(Icons.speed_rounded, size: 18, color: AppTheme.amberHandle),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Speed & Velocity',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20, color: Colors.white70),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => widget.provider.setActiveTool('none'),
              ),
            ],
          ),
          const SizedBox(height: 4),

          SizedBox(
            height: 34,
            child: TabBar(
              controller: _tabController,
              indicatorColor: AppTheme.amberHandle,
              indicatorWeight: 2.5,
              labelColor: Colors.white,
              unselectedLabelColor: AppTheme.textMuted,
              labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              unselectedLabelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
              tabs: const [
                Tab(text: 'Speed Slider'),
                Tab(text: 'Velocity Curves'),
              ],
            ),
          ),

          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // Tab 1: Smooth Speed Slider (0.25x - 4.0x)
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppTheme.amberHandle.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppTheme.amberHandle.withOpacity(0.6)),
                              ),
                              child: Text(
                                '${currentSpeed.toStringAsFixed(2)}x',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.amberHandle,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              speedTag,
                              style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                            ),
                          ],
                        ),
                        TextButton(
                          onPressed: (currentSpeed - 1.0).abs() < 0.01
                              ? null
                              : () => widget.provider.updateClipSpeed(widget.provider.selectedClipIndex, 1.0),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            'Reset 1.0x',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: (currentSpeed - 1.0).abs() < 0.01 ? Colors.white24 : AppTheme.cyan,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: AppTheme.amberHandle,
                        inactiveTrackColor: AppTheme.stroke,
                        thumbColor: AppTheme.amberHandle,
                        overlayColor: AppTheme.amberHandle.withOpacity(0.2),
                        trackHeight: 4,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                      ),
                      child: Slider(
                        value: currentSpeed,
                        min: 0.25,
                        max: 4.0,
                        divisions: 75,
                        onChanged: (val) {
                          final rounded = double.parse(val.toStringAsFixed(2));
                          widget.provider.updateClipSpeed(widget.provider.selectedClipIndex, rounded);
                        },
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('0.25x', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
                          Text('1.0x', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
                          Text('2.0x', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
                          Text('3.0x', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
                          Text('4.0x', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
                        ],
                      ),
                    ),
                  ],
                ),

                // Tab 2: Velocity Curve Ramping (Pro Free)
                ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  itemCount: velocityCurves.length,
                  itemBuilder: (context, index) {
                    final curve = velocityCurves[index];
                    final speed = curve['speed'] as double;
                    final isSelected = (currentSpeed - speed).abs() < 0.05;

                    return GestureDetector(
                      onTap: () {
                        widget.provider.updateClipSpeed(widget.provider.selectedClipIndex, speed);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Applied "${curve['name']}" velocity speed ramp!'),
                            duration: const Duration(milliseconds: 1000),
                            backgroundColor: AppTheme.surfaceCard,
                          ),
                        );
                      },
                      child: Container(
                        width: 130,
                        margin: const EdgeInsets.only(right: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isSelected ? AppTheme.amberHandle.withOpacity(0.2) : AppTheme.surfaceCard,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected ? AppTheme.amberHandle : AppTheme.stroke,
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Icon(curve['icon'] as IconData, size: 20, color: AppTheme.amberHandle),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppTheme.amberHandle.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    curve['badge'] as String,
                                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.amberHandle),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              curve['name'] as String,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                            Text(
                              curve['desc'] as String,
                              style: const TextStyle(fontSize: 10, color: AppTheme.textSecondary),
                              maxLines: 2,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
