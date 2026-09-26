import 'package:flutter/material.dart';
import '../../../core/api/study_requests_api.dart';
import '../../../core/models/study_request.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Full-screen version of the study-request search/link flow (used when
/// navigating directly, e.g. from a notification), returning the selected
/// request's id via [Navigator.pop].
class LinkRequestScreen extends StatefulWidget {
  const LinkRequestScreen({super.key});

  @override
  State<LinkRequestScreen> createState() => _LinkRequestScreenState();
}

class _LinkRequestScreenState extends State<LinkRequestScreen> {
  final _api = StudyRequestsApi();
  final _searchController = TextEditingController();
  List<StudyRequest>? _requests;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final requests = await _api.list(status: StudyRequestStatus.pending);
      setState(() {
        _requests = requests;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.linkRequest_failedToLoad);
        _loading = false;
      });
    }
  }

  List<StudyRequest> get _filtered {
    final query = _searchController.text.trim().toLowerCase();
    final list = _requests ?? [];
    if (query.isEmpty) return list;
    return list
        .where((r) =>
            r.patientName.toLowerCase().contains(query) ||
            (r.patientId?.toLowerCase().contains(query) ?? false))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.linkRequest_title)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppTheme.spacing),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: l10n.linkRequest_searchHint,
                prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const LoadingShimmerList()
                : _error != null
                    ? ErrorView(message: _error!, onRetry: _load)
                    : _filtered.isEmpty
                        ? EmptyView(icon: Icons.assignment_outlined, title: l10n.linkRequest_noPendingRequestsFound)
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacing),
                            itemCount: _filtered.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final r = _filtered[index];
                              return ListTile(
                                tileColor: AppColors.surface,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
                                    side: const BorderSide(color: AppColors.border)),
                                title: Text(r.patientName, style: const TextStyle(color: AppColors.textPrimary)),
                                subtitle: Text(
                                  '${r.modality.label(l10n)} · ${r.accessionCode ?? r.patientId ?? '—'}',
                                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                                ),
                                trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                                onTap: () => Navigator.of(context).pop(r.id),
                              );
                            },
                          ),
          ),
        ],
      )),
    );
  }
}
