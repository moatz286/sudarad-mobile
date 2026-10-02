import 'package:flutter/material.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Center-admin: studies with a finalized report not yet released to their
/// patient — capture consent, release (individually or in bulk), matching
/// the web app's PendingReleaseList. Revoking an already-released study
/// lives on the study's own detail screen instead (this list only ever
/// shows not-yet-released studies, so a released one has nothing to
/// revoke from here).
class PatientReleaseScreen extends StatefulWidget {
  const PatientReleaseScreen({super.key});

  @override
  State<PatientReleaseScreen> createState() => _PatientReleaseScreenState();
}

class _PatientReleaseScreenState extends State<PatientReleaseScreen> {
  final _api = StudiesApi();
  List<PendingReleaseStudy> _studies = [];
  int _page = 1;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  final Set<String> _selected = {};
  final Set<String> _busy = {};
  bool _bulkBusy = false;

  static const _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _selected.clear();
    });
    try {
      final result = await _api.pendingRelease(page: 1, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _studies = result.data;
        _page = result.page;
        _hasMore = result.hasMore;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.patientRelease_loadError);
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (!_hasMore || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final result = await _api.pendingRelease(page: _page + 1, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _studies = [..._studies, ...result.data];
        _page = result.page;
        _hasMore = result.hasMore;
      });
    } catch (_) {
      // Best-effort — what's already loaded stays usable either way.
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _captureConsent(PendingReleaseStudy s) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy.add(s.studyId));
    try {
      await _api.captureConsent(s.studyId);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.patientRelease_consentCapturedSuccess)));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e, fallback: l10n.patientRelease_actionFailed))));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(s.studyId));
    }
  }

  Future<void> _release(PendingReleaseStudy s) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await _confirmRelease(l10n, alreadyConsented: s.consentCaptured);
    if (confirmed == null || !mounted) return;

    setState(() => _busy.add(s.studyId));
    try {
      await _api.releaseStudy(s.studyId, consentConfirmed: confirmed);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.patientRelease_releaseSuccess)));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e, fallback: l10n.patientRelease_actionFailed))));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(s.studyId));
    }
  }

  /// Returns the `consentConfirmed` value to send, or null if cancelled.
  /// Already-consented studies skip straight to a plain confirmation —
  /// there's nothing left to confirm.
  Future<bool?> _confirmRelease(AppLocalizations l10n, {required bool alreadyConsented}) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.patientRelease_releaseConfirmTitle),
        content: Text(
          alreadyConsented ? l10n.patientRelease_releaseConfirmMessage : l10n.patientRelease_releaseConsentMessage,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.common_cancel)),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.patientRelease_releaseButton),
          ),
        ],
      ),
    );
  }

  Future<void> _bulkRelease() async {
    final l10n = AppLocalizations.of(context)!;
    final selectedStudies = _studies.where((s) => _selected.contains(s.studyId)).toList();
    final allConsented = selectedStudies.every((s) => s.consentCaptured);
    final confirmed = await _confirmRelease(l10n, alreadyConsented: allConsented);
    if (confirmed == null || !mounted) return;

    setState(() => _bulkBusy = true);
    try {
      await _api.bulkRelease(_selected.toList(), consentConfirmed: confirmed);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.patientRelease_bulkReleaseSuccess)));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e, fallback: l10n.patientRelease_actionFailed))));
      }
    } finally {
      if (mounted) setState(() => _bulkBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.patientRelease_title),
        actions: [
          if (_selected.isNotEmpty)
            TextButton.icon(
              onPressed: _bulkBusy ? null : _bulkRelease,
              icon: _bulkBusy
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send_rounded, size: 18),
              label: Text(l10n.patientRelease_releaseSelected(_selected.length)),
            ),
        ],
      ),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _studies.isEmpty
                  ? RefreshIndicator(
                      onRefresh: () => withCacheBypass(_load),
                      child: ListView(
                        children: [
                          const SizedBox(height: 80),
                          EmptyView(icon: Icons.mark_email_read_outlined, title: l10n.patientRelease_emptyTitle),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () => withCacheBypass(_load),
                      child: ListView.separated(
                        padding: const EdgeInsets.all(AppTheme.spacing),
                        itemCount: _studies.length + (_hasMore ? 1 : 0),
                        separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
                        itemBuilder: (context, index) {
                          if (index >= _studies.length) {
                            return Center(
                              child: TextButton(
                                onPressed: _loadingMore ? null : _loadMore,
                                child: _loadingMore
                                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                    : Text(l10n.common_loadMore),
                              ),
                            );
                          }
                          return _studyCard(_studies[index], l10n);
                        },
                      ),
                    ),
      ),
    );
  }

  Widget _studyCard(PendingReleaseStudy s, AppLocalizations l10n) {
    final busy = _busy.contains(s.studyId);
    final selected = _selected.contains(s.studyId);
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacing),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: selected ? 1.5 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Checkbox(
                value: selected,
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _selected.add(s.studyId);
                  } else {
                    _selected.remove(s.studyId);
                  }
                }),
              ),
              Expanded(
                child: Text(s.studyInstanceUID, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
              ),
              if (s.recommendClinicalDelivery)
                Tooltip(
                  message: l10n.patientRelease_recommendClinicalDelivery,
                  child: const Icon(Icons.local_hospital_outlined, color: AppColors.amber, size: 18),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (s.maskedPhone != null)
                  Text(s.maskedPhone!, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                if (s.finalizedAt != null)
                  Text(l10n.patientRelease_finalizedOn(KhartoumDateFormat('MMM d, yyyy').format(s.finalizedAt!)),
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      s.consentCaptured ? Icons.check_circle_outline : Icons.circle_outlined,
                      size: 14,
                      color: s.consentCaptured ? AppColors.success : AppColors.textMuted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      s.consentCaptured ? l10n.patientRelease_consentCaptured : l10n.patientRelease_consentNotCaptured,
                      style: TextStyle(color: s.consentCaptured ? AppColors.success : AppColors.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (!s.consentCaptured)
                TextButton(
                  onPressed: busy ? null : () => _captureConsent(s),
                  child: Text(l10n.patientRelease_captureConsentButton),
                ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: busy ? null : () => _release(s),
                child: busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(l10n.patientRelease_releaseButton),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
