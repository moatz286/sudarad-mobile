import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../core/api/teaching_library_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Drill-down viewer for a [LibraryMindMap]'s node tree — tapping a node
/// navigates into its children, with breadcrumb-style navigation back up
/// via [_path]/[_goToDepth].
class MindMapViewerScreen extends StatefulWidget {
  final String title;
  final MindMapNode root;

  /// When set, the cases curators pinned to this map's nodes are loaded and
  /// listed under the node they belong to.
  final String? mindMapId;

  /// Injectable for tests.
  final TeachingLibraryApi? api;

  const MindMapViewerScreen({super.key, required this.title, required this.root, this.mindMapId, this.api});

  @override
  State<MindMapViewerScreen> createState() => _MindMapViewerScreenState();
}

class _MindMapViewerScreenState extends State<MindMapViewerScreen> {
  late List<MindMapNode> _path = [widget.root];
  List<MindMapCase> _cases = const [];

  @override
  void initState() {
    super.initState();
    _loadCases();
  }

  // Best effort: a map without cases (or a failed request) just shows no
  // case section rather than blocking the tree.
  Future<void> _loadCases() async {
    final id = widget.mindMapId;
    if (id == null) return;
    try {
      final cases = await (widget.api ?? TeachingLibraryApi()).mindMapCases(id);
      if (mounted) setState(() => _cases = cases);
    } catch (_) {}
  }

  MindMapNode get _current => _path.last;

  void _goToChild(MindMapNode child) => setState(() => _path.add(child));

  void _goToDepth(int index) => setState(() => _path = _path.sublist(0, index + 1));

  void _goHome() => setState(() => _path = [widget.root]);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final node = _current;
    final nodeCases = _cases.where((c) => c.nodeId == node.id).toList();
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (_path.length > 1)
            IconButton(
              onPressed: _goHome,
              icon: const Icon(Icons.home_outlined),
              tooltip: l10n.mindMapViewer_backToStart,
            ),
        ],
      ),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTheme.spacing),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_path.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: AppTheme.spacing),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < _path.length; i++) ...[
                        if (i > 0)
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 4),
                            child: Icon(Icons.chevron_right, size: 14, color: AppColors.textMuted),
                          ),
                        InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: i == _path.length - 1 ? null : () => _goToDepth(i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                            child: Text(
                              _path[i].label,
                              style: TextStyle(
                                color: i == _path.length - 1 ? AppColors.textPrimary : AppColors.primary,
                                fontSize: 12,
                                fontWeight: i == _path.length - 1 ? FontWeight.w600 : FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            Text(
              node.label,
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 22, fontWeight: FontWeight.w700),
            ),
            if (node.imageUrl != null && node.imageUrl!.isNotEmpty) ...[
              const SizedBox(height: AppTheme.spacing),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                child: CachedNetworkImage(
                  imageUrl: node.imageUrl!,
                  width: double.infinity,
                  height: 180,
                  fit: BoxFit.cover,
                  placeholder: (context, url) => Container(
                    height: 180,
                    color: AppColors.surfaceAlt,
                    child: const Center(child: CircularProgressIndicator(color: AppColors.primary)),
                  ),
                  errorWidget: (context, url, error) => Container(
                    height: 180,
                    color: AppColors.surfaceAlt,
                    child: const Icon(Icons.broken_image_outlined, color: AppColors.textMuted),
                  ),
                ),
              ),
            ],
            if (node.info != null && node.info!.isNotEmpty) ...[
              const SizedBox(height: AppTheme.spacing),
              Text(
                node.info!,
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 14, height: 1.5),
              ),
            ],
            if (nodeCases.isNotEmpty) ...[
              const SizedBox(height: AppTheme.spacing * 1.5),
              Text(
                l10n.mindMapViewer_cases(nodeCases.length),
                key: const Key('node-cases-heading'),
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppTheme.gap),
              for (final c in nodeCases)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: AppTheme.gap),
                  padding: const EdgeInsets.all(AppTheme.spacing),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          [c.modality, c.modalitySubtype].where((s) => s != null && s.isNotEmpty).join(' · '),
                          if (c.description != null && c.description!.isNotEmpty) c.description!,
                        ].where((s) => s.isNotEmpty).join(' — '),
                        style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                      ),
                      if (c.summary != null && c.summary!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          c.summary!,
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 14, height: 1.5),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
            const SizedBox(height: AppTheme.spacing * 1.5),
            if (node.children.isEmpty)
              Text(
                l10n.mindMapViewer_endOfBranch,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 13, fontStyle: FontStyle.italic),
              )
            else ...[
              Text(
                l10n.mindMapViewer_explore,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppTheme.gap),
              for (final child in node.children)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.gap),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    onTap: () => _goToChild(child),
                    child: Container(
                      padding: const EdgeInsets.all(AppTheme.spacing),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              child.label,
                              style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                            ),
                          ),
                          const Icon(Icons.chevron_right, color: AppColors.textMuted),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
      )),
    );
  }
}
