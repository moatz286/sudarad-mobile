import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/study_request.dart' show Modality;
import '../../../core/providers/dicom_listener_provider.dart';
import '../../../core/providers/ethernet_provider.dart';
import '../../../core/services/dicom_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/modality_picker.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'link_study_request_sheet.dart';

/// Technician-only: lets the center admin receive a DICOM study directly
/// from a scanner over the local network (ethernet or WiFi), by running
/// the native C-STORE listener ([dicomListenerProvider]). Shows
/// network/scanner connectivity status, lets the technician configure the
/// scanner IP and destination AE title, and start/stop listening.
class DirectReceiveScreen extends ConsumerStatefulWidget {
  const DirectReceiveScreen({super.key});

  @override
  ConsumerState<DirectReceiveScreen> createState() => _DirectReceiveScreenState();
}

class _DirectReceiveScreenState extends ConsumerState<DirectReceiveScreen> {
  final _scannerIpController = TextEditingController();
  final _aeTitleController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scannerIpController.text = ref.read(ethernetProvider).scannerIP;
      _aeTitleController.text = ref.read(dicomListenerProvider).aeTitle;
    });
  }

  @override
  void dispose() {
    _scannerIpController.dispose();
    _aeTitleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ethernet = ref.watch(ethernetProvider);
    final listener = ref.watch(dicomListenerProvider);

    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        Row(
          children: [
            Expanded(
              child: _statusCard(
                icon: Icons.cable_rounded,
                label: l10n.directReceive_networkLabel,
                value: ethernet.isConnected ? (ethernet.ip ?? l10n.directReceive_connected) : l10n.directReceive_disconnected,
                ok: ethernet.isConnected,
              ),
            ),
            const SizedBox(width: AppTheme.gap),
            Expanded(
              child: _statusCard(
                icon: Icons.wifi_tethering_rounded,
                label: l10n.directReceive_scannerLabel,
                value: ethernet.scannerReachable ? l10n.directReceive_reachable : l10n.directReceive_notReachable,
                ok: ethernet.scannerReachable,
                loading: ethernet.checkingScanner,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTheme.gap),
        Container(
          padding: const EdgeInsets.all(AppTheme.spacing),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.directReceive_scannerConfiguration,
                  style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              _configRow(l10n.directReceive_tabletIp, ethernet.ip ?? l10n.directReceive_notConnected),
              _configRow(l10n.directReceive_port, '${DicomService.defaultPort}'),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _aeTitleController,
                      enabled: !listener.isListening,
                      textCapitalization: TextCapitalization.characters,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: InputDecoration(
                        labelText: l10n.directReceive_aeTitleLabel,
                        helperText: l10n.directReceive_aeTitleHelper,
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.check_rounded, color: AppColors.primary),
                    onPressed: listener.isListening
                        ? null
                        : () => ref.read(dicomListenerProvider.notifier).setAeTitle(_aeTitleController.text),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _scannerIpController,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: InputDecoration(labelText: l10n.directReceive_scannerIpLabel, isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.check_rounded, color: AppColors.primary),
                    onPressed: () => ref.read(ethernetProvider.notifier).setScannerIP(_scannerIpController.text.trim()),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTheme.spacing),
        ElevatedButton.icon(
          onPressed: !ethernet.isConnected
              ? null
              : () {
                  if (listener.isListening) {
                    ref.read(dicomListenerProvider.notifier).stop();
                  } else {
                    ref.read(dicomListenerProvider.notifier).start();
                  }
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: listener.isListening ? AppColors.danger : AppColors.success,
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
          icon: Icon(listener.isListening ? Icons.stop_rounded : Icons.play_arrow_rounded),
          label: Text(listener.isListening ? l10n.directReceive_stopListening : l10n.directReceive_startListening),
        ),
        if (listener.error != null) ...[
          const SizedBox(height: 8),
          Text(listener.error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
        ],
        const SizedBox(height: 24),
        Text(l10n.directReceive_incomingStudies,
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (listener.pendingStudies.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Column(
              children: [
                Icon(
                  listener.isListening ? Icons.sensors_rounded : Icons.sensors_off_rounded,
                  color: AppColors.textMuted,
                  size: 40,
                ),
                const SizedBox(height: 12),
                Text(
                  listener.isListening ? l10n.directReceive_waitingForScanner : l10n.directReceive_startListeningToReceive,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
            ),
          )
        else
          ...listener.pendingStudies.values.map((study) => Padding(
                padding: const EdgeInsets.only(bottom: AppTheme.gap),
                child: _StudyTile(studyUID: study.studyUID),
              )),
      ],
    );
  }

  Widget _statusCard({required IconData icon, required String label, required String value, required bool ok, bool loading = false}) {
    final color = ok ? AppColors.success : AppColors.danger;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 6),
              Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 8),
          if (loading)
            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
          else
            Text(value, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _configRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(width: 90, child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 12))),
          Expanded(
            child: Text(value,
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 13, fontFamily: 'monospace')),
          ),
        ],
      ),
    );
  }
}

class _StudyTile extends ConsumerWidget {
  final String studyUID;
  const _StudyTile({required this.studyUID});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final study = ref.watch(dicomListenerProvider).pendingStudies[studyUID];
    if (study == null) return const SizedBox.shrink();

    final (label, color) = switch (study.status) {
      DicomStudyStatus.receiving => (l10n.directReceive_statusReceiving, AppColors.amber),
      DicomStudyStatus.ready => (l10n.directReceive_statusReady, AppColors.primary),
      DicomStudyStatus.matched => (l10n.directReceive_statusMatched, AppColors.success),
      DicomStudyStatus.linking => (l10n.directReceive_statusLinking, AppColors.cyan),
      DicomStudyStatus.queued => (l10n.directReceive_statusUploading, AppColors.primary),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (study.modality != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.modalityColor(study.modality!).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(study.modality!,
                      style: TextStyle(color: AppColors.modalityColor(study.modality!), fontSize: 11, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 8),
              ],
              Text(l10n.directReceive_filesCount(study.files.length), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(999)),
                child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            study.patientName ?? study.studyUID,
            style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis,
          ),
          if (study.status == DicomStudyStatus.receiving) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(backgroundColor: AppColors.border, color: AppColors.amber),
          ],
          if (study.status == DicomStudyStatus.ready || study.status == DicomStudyStatus.matched) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  final requestId = await showLinkStudyRequestSheet(context, autoMatch: study.matchedRequest);
                  // Unlinked studies can't be uploaded: cancelling the sheet cancels the upload.
                  if (requestId == null) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.technicianUpload_linkRequired)),
                    );
                    return;
                  }
                  // Prefer the matched request's already-valid modality, else
                  // try mapping the raw DICOM tag, else ask - the raw tag
                  // (e.g. "OT", "US") isn't necessarily one of the backend's
                  // supported values and must never be sent through as-is.
                  Modality? modality = study.matchedRequest?.modality ??
                      (study.modality != null ? Modality.fromDicomTag(study.modality!) : null);
                  if (modality == null) {
                    if (!context.mounted) return;
                    modality = await promptModality(context);
                    if (modality == null) return;
                  }
                  if (!context.mounted) return;
                  ref.read(dicomListenerProvider.notifier).linkAndQueueUpload(
                        study.studyUID,
                        studyRequestId: requestId,
                        modality: modality,
                      );
                },
                child: Text(l10n.directReceive_linkAndUpload),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
