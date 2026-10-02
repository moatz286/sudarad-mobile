import 'package:flutter/material.dart';
import '../../../core/api/study_requests_api.dart';
import '../../../core/models/study_request.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/qr_scanner_screen.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Shown after a study is received and ready to be linked to a pending
/// study request. If [autoMatch] is provided it's surfaced first with a
/// one-tap confirm; otherwise the technician searches manually.
///
/// Linking is required: a study can't be uploaded without a request, so the
/// only ways out are picking a request (returns its id) or cancelling
/// (returns null — callers must then not upload).
Future<String?> showLinkStudyRequestSheet(
  BuildContext context, {
  StudyRequest? autoMatch,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _LinkStudyRequestSheet(autoMatch: autoMatch),
  );
}

class _LinkStudyRequestSheet extends StatefulWidget {
  final StudyRequest? autoMatch;
  const _LinkStudyRequestSheet({this.autoMatch});

  @override
  State<_LinkStudyRequestSheet> createState() => _LinkStudyRequestSheetState();
}

class _LinkStudyRequestSheetState extends State<_LinkStudyRequestSheet> {
  final _api = StudyRequestsApi();
  final _searchController = TextEditingController();
  List<StudyRequest> _results = [];
  bool _searching = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() => _searching = true);
    try {
      final all = await _api.list(status: StudyRequestStatus.pending);
      final query = _searchController.text.trim().toLowerCase();
      setState(() {
        _results = query.isEmpty
            ? all
            : all
                .where((r) =>
                    r.patientName.toLowerCase().contains(query) ||
                    (r.patientId?.toLowerCase().contains(query) ?? false) ||
                    (r.accessionCode?.toLowerCase().contains(query) ?? false))
                .toList();
        _searching = false;
      });
    } catch (_) {
      setState(() => _searching = false);
    }
  }

  Future<void> _scanQr() async {
    final granted = await PermissionService.ensureCamera();
    if (!mounted || !granted) return;
    final l10n = AppLocalizations.of(context)!;
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (code == null || !mounted) return;

    try {
      final result = await _api.qrLookup(code);
      if (!mounted) return;
      _searchController.text = result.patientId;
      await _search();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.createStudyRequest_qrLookupFailed)),
        );
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        final l10n = AppLocalizations.of(context)!;
        return Padding(
          padding: const EdgeInsets.all(AppTheme.spacing),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.linkStudyRequestSheet_title,
                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(l10n.linkStudyRequestSheet_requiredHint,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              const SizedBox(height: 16),
              if (widget.autoMatch != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
                    border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.verified_rounded, color: AppColors.success),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.autoMatch!.patientName,
                                style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                            Text(l10n.linkStudyRequestSheet_matchedAutomatically,
                                style: const TextStyle(color: AppColors.success, fontSize: 12)),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(widget.autoMatch!.id),
                        child: Text(l10n.linkStudyRequestSheet_confirm),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(l10n.linkStudyRequestSheet_orSearchManually, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: _searchController,
                style: const TextStyle(color: AppColors.textPrimary),
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  hintText: l10n.linkStudyRequestSheet_searchHint,
                  prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l10n.linkStudyRequestSheet_scanQr,
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        onPressed: _scanQr,
                      ),
                      IconButton(
                        icon: const Icon(Icons.search_rounded),
                        onPressed: _search,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _searching
                    ? const Center(child: CircularProgressIndicator())
                    : _results.isEmpty
                        ? Center(
                            child: Text(l10n.linkStudyRequestSheet_noMatchingRequests, style: const TextStyle(color: AppColors.textSecondary)),
                          )
                        : ListView.separated(
                            controller: scrollController,
                            itemCount: _results.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final r = _results[index];
                              return ListTile(
                                tileColor: AppColors.surfaceAlt,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.buttonRadius)),
                                title: Text(r.patientName, style: const TextStyle(color: AppColors.textPrimary)),
                                subtitle: Text(
                                  '${r.modality.label(l10n)} · ${r.accessionCode ?? r.patientId ?? '—'}',
                                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                                ),
                                onTap: () => Navigator.of(context).pop(r.id),
                              );
                            },
                          ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.common_cancel, style: const TextStyle(color: AppColors.textMuted)),
              ),
            ],
          ),
        );
      },
    );
  }
}
