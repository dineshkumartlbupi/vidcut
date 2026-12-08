import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:uuid/uuid.dart';

import '../state/editor_provider.dart';
import '../models/project.dart';
import '../models/video_clip.dart';
import '../models/audio_track.dart';
import '../models/text_layer.dart';
import '../core/constants.dart';
import '../core/sample_assets.dart';
import '../core/theme.dart';
import 'editor_screen.dart';
import 'media_picker_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<EditorProvider>();
    final projects = provider.projects;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 48,
        centerTitle: false,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppTheme.primary, AppTheme.cyan],
                ),
                borderRadius: BorderRadius.circular(7),
              ),
              child: const Icon(Icons.movie_creation_rounded, size: 15, color: Colors.white),
            ),
            const SizedBox(width: 8),
            const Text(
              'VidCut',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: 0.3),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline_rounded, size: 20, color: Colors.white70),
            tooltip: 'Quick Guide',
            padding: const EdgeInsets.symmetric(horizontal: 6),
            constraints: const BoxConstraints(),
            onPressed: () => _showQuickGuide(context),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined, size: 20, color: Colors.white70),
            tooltip: 'Settings',
            padding: const EdgeInsets.symmetric(horizontal: 10),
            constraints: const BoxConstraints(),
            onPressed: () => _showSettings(context),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. New Project & Quick Actions
            _buildNewProjectHero(context, provider),

            const SizedBox(height: 16),

            // 2. Reel Presets
            const Text(
              'Reel Presets',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white),
            ),
            const SizedBox(height: 8),
            _buildViralThemesCarousel(context, provider),

            const SizedBox(height: 14),

            // 3. Quick Tools
            const Text(
              'Tools',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white),
            ),
            const SizedBox(height: 8),
            _buildQuickToolsRow(context, provider),

            const SizedBox(height: 14),

            // 4. Stock Clips
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Stock Clips',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white),
                ),
                Text(
                  '${SampleAssets.stockVideos.length} Clips',
                  style: const TextStyle(fontSize: 10.5, color: AppTheme.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _buildStockClipsCarousel(context, provider),

            const SizedBox(height: 16),

            // 5. Draft Projects
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'My Projects',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white),
                ),
                Text(
                  '${projects.length} Saved',
                  style: const TextStyle(fontSize: 10.5, color: AppTheme.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (projects.isEmpty)
              _buildEmptyProjectsCard(context)
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: projects.length,
                itemBuilder: (context, index) {
                  return _buildProjectItem(context, provider, projects[index]);
                },
              ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildNewProjectHero(BuildContext context, EditorProvider provider) {
    return Column(
      children: [
        // Primary New Project card (CapCut / VN style)
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MediaPickerScreen()),
              );
            },
            child: Ink(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF7C3AED), Color(0xFF5B21B6)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withOpacity(0.12)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Icon(Icons.add_rounded, size: 22, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'New Project',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 1),
                        Text(
                          'Edit videos, photos & reels',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.white70),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        // Secondary quick actions
        Row(
          children: [
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const MediaPickerScreen()),
                    );
                  },
                  child: Ink(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceCard,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.stroke),
                    ),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.photo_library_outlined, size: 15, color: AppTheme.pinkNeon),
                          SizedBox(width: 6),
                          Text(
                            'Photos to Reel',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const MediaPickerScreen()),
                    );
                  },
                  child: Ink(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceCard,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.stroke),
                    ),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.audiotrack_outlined, size: 15, color: AppTheme.cyan),
                          SizedBox(width: 6),
                          Text(
                            'Extract Audio',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildViralThemesCarousel(BuildContext context, EditorProvider provider) {
    final themes = [
      {
        'title': 'Cyberpunk Neon',
        'subtitle': 'Futuristic glow & trap beat',
        'sample': SampleAssets.stockVideos[0],
        'music': SampleAssets.musicTracks[1],
        'filter': 'cyberpunk',
        'text': 'Neon Nights ✨',
        'color': AppTheme.primary,
      },
      {
        'title': 'Teal & Orange Cinema',
        'subtitle': 'Hollywood beach blockbuster',
        'sample': SampleAssets.stockVideos[1],
        'music': SampleAssets.musicTracks[2],
        'filter': 'teal_orange',
        'text': 'Ocean Dreams 🌊',
        'color': AppTheme.cyan,
      },
      {
        'title': 'Vintage Lo-Fi Vlog',
        'subtitle': 'Warm 90s coffee aesthetic',
        'sample': SampleAssets.stockVideos[4],
        'music': SampleAssets.musicTracks[0],
        'filter': 'vintage',
        'text': 'Morning Coffee ☕',
        'color': AppTheme.amberHandle,
      },
      {
        'title': 'High Energy Action',
        'subtitle': 'Fast-paced street hype',
        'sample': SampleAssets.stockVideos[2],
        'music': SampleAssets.musicTracks[3],
        'filter': 'vibrant',
        'text': 'Workout Grind 💯',
        'color': AppTheme.redPlayhead,
      },
    ];

    return SizedBox(
      height: 112,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: themes.length,
        itemBuilder: (context, index) {
          final t = themes[index];
          final sample = t['sample'] as SampleVideoAsset;
          final music = t['music'] as SampleAudioAsset;
          final themeColor = t['color'] as Color;

          return GestureDetector(
            onTap: () async {
              // 1-Tap creation: creates full configured project with video, music, filter, and text layer
              final proj = VideoProject(
                id: const Uuid().v4(),
                name: '${t['title']} Reel',
                thumbnailUrl: sample.thumbnailUrl,
                aspectRatio: AspectRatioPreset.ratio9_16,
                clips: [
                  VideoClip(
                    id: const Uuid().v4(),
                    path: sample.videoUrl,
                    isRemote: true,
                    title: sample.title,
                    thumbnailUrl: sample.thumbnailUrl,
                    durationMs: (sample.durationSeconds * 1000).toInt(),
                    filterId: t['filter'] as String,
                  ),
                ],
                audioTracks: [
                  AudioTrack(
                    id: const Uuid().v4(),
                    title: music.title,
                    artist: music.artist,
                    audioUrl: music.audioUrl,
                    durationMs: (music.durationSeconds * 1000).toInt(),
                    volume: 0.85,
                  ),
                ],
                textLayers: [
                  TextLayer(
                    id: const Uuid().v4(),
                    text: t['text'] as String,
                    xPercent: 0.5,
                    yPercent: 0.35,
                    fontSize: 26,
                  ),
                ],
              );

              await provider.createNewProject(
                name: proj.name,
                ratio: proj.aspectRatio,
                initialClips: proj.clips,
              );
              provider.currentProject?.audioTracks = proj.audioTracks;
              provider.currentProject?.textLayers = proj.textLayers;
              await provider.saveCurrentProject();

              if (context.mounted) {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const EditorScreen()),
                );
              }
            },
            child: Container(
              width: 128,
              margin: const EdgeInsets.only(right: 8, top: 2, bottom: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: themeColor.withOpacity(0.65), width: 1.2),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(imageUrl: sample.thumbnailUrl, fit: BoxFit.cover),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.transparent, Colors.black.withOpacity(0.88)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 7,
                    left: 7,
                    right: 7,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t['title'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        Text(
                          t['subtitle'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 9, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildQuickToolsRow(BuildContext context, EditorProvider provider) {
    final tools = [
      {'icon': Icons.content_cut_rounded, 'name': 'Trim Video', 'color': AppTheme.amberHandle},
      {'icon': Icons.speed_rounded, 'name': 'Slow-Mo', 'color': AppTheme.cyan},
      {'icon': Icons.auto_fix_high_rounded, 'name': 'Color Filters', 'color': AppTheme.primaryLight},
      {'icon': Icons.audiotrack_rounded, 'name': 'Music & SFX', 'color': AppTheme.emeraldGreen},
    ];

    return Row(
      children: tools.map((tool) {
        return Expanded(
          child: GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MediaPickerScreen()),
              );
            },
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              decoration: BoxDecoration(
                color: AppTheme.surfaceCard,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.stroke),
              ),
              child: Column(
                children: [
                  Icon(tool['icon'] as IconData, color: tool['color'] as Color, size: 17),
                  const SizedBox(height: 4),
                  Text(
                    tool['name'] as String,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildStockClipsCarousel(BuildContext context, EditorProvider provider) {
    return SizedBox(
      height: 94,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: SampleAssets.stockVideos.length,
        itemBuilder: (context, index) {
          final clip = SampleAssets.stockVideos[index];

          return GestureDetector(
            onTap: () async {
              await provider.createNewProject(
                name: clip.title,
                initialClips: [
                  VideoClip.fromSample(clip),
                ],
              );
              if (context.mounted) {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const EditorScreen()),
                );
              }
            },
            child: Container(
              width: 118,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.stroke),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: clip.thumbnailUrl,
                    fit: BoxFit.cover,
                  ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.transparent, Colors.black.withOpacity(0.85)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        clip.category,
                        style: const TextStyle(color: AppTheme.cyan, fontSize: 8.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 6,
                    left: 6,
                    right: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          clip.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        Text(
                          clip.durationStr,
                          style: const TextStyle(fontSize: 9.5, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildProjectItem(BuildContext context, EditorProvider provider, VideoProject project) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.stroke),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () async {
          await provider.openProject(project);
          if (context.mounted) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const EditorScreen()),
            );
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(7),
                ),
                clipBehavior: Clip.antiAlias,
                child: project.thumbnailUrl.isNotEmpty
                    ? CachedNetworkImage(imageUrl: project.thumbnailUrl, fit: BoxFit.cover)
                    : const Center(child: Icon(Icons.movie_outlined, size: 16, color: Colors.white38)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      project.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${project.aspectRatio.name} • ${project.formattedDuration} • ${project.clips.length} Clips',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 9.5, color: AppTheme.textMuted),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.more_vert, size: 16, color: Colors.white70),
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(),
                onPressed: () {
                  _showProjectOptions(context, provider, project);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyProjectsCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.stroke),
      ),
      child: const Center(
        child: Column(
          children: [
            Icon(Icons.video_library_outlined, size: 30, color: AppTheme.textMuted),
            SizedBox(height: 8),
            Text(
              'No projects yet',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            SizedBox(height: 3),
            Text(
              'Tap Start New Project or choose a 1-Tap Theme above to begin!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  void _showQuickGuide(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surfaceElevated,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Row(
                        children: [
                          Icon(Icons.auto_awesome, color: AppTheme.cyan, size: 20),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Quick Editing Guide',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildGuideStep('1', 'Drag the Red Line', 'Move the playhead to the exact point in your video where you want to edit or cut.'),
                const SizedBox(height: 12),
                _buildGuideStep('2', 'Tap "Split" to Cut', 'One tap slices your video into two segments so you can delete or style parts independently.'),
                const SizedBox(height: 12),
                _buildGuideStep('3', 'Add Filters, Music & Text', 'Choose from Hollywood color grades, royalty-free audio tracks, and animated viral text overlays.'),
                const SizedBox(height: 12),
                _buildGuideStep('4', 'Export in 4K', 'Tap Export in the top right corner to instantly render and share to Instagram, TikTok, or YouTube.'),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Got it! Let\'s Edit ✨'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildGuideStep(String number, String title, String description) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: const BoxDecoration(
            color: AppTheme.primary,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              number,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.3),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showProjectOptions(BuildContext context, EditorProvider provider, VideoProject project) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surfaceElevated,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.edit_outlined, color: AppTheme.primaryLight),
                  title: const Text('Open in Editor', style: TextStyle(color: Colors.white)),
                  onTap: () {
                    Navigator.pop(ctx);
                    provider.openProject(project);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const EditorScreen()));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: AppTheme.redPlayhead),
                  title: const Text('Delete Project', style: TextStyle(color: AppTheme.redPlayhead)),
                  onTap: () {
                    Navigator.pop(ctx);
                    provider.deleteProject(project.id);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showSettings(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surfaceElevated,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'VidCut Video Editor',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Version 1.0.0 (Release Build) • Target SDK 35',
                  style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                ),
                const Divider(color: AppTheme.stroke, height: 24),
                const Text(
                  'Permissions & Compliance',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppTheme.cyan),
                ),
                const SizedBox(height: 4),
                const Text(
                  'VidCut uses Android 14 Media Storage permissions solely for loading and exporting user-selected videos.',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
