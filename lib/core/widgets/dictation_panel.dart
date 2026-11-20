import 'package:flutter/material.dart';
import '../../l10n/generated/app_localizations.dart';
import '../speech/dictation_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// One "Insert into …" action shown under the transcript.
class DictationInsertTarget {
  final String label;
  final void Function(String text) onInsert;

  const DictationInsertTarget({required this.label, required this.onInsert});
}

/// Mobile counterpart of the web report form's "Speech-to-text" card: start/
/// stop dictation, a live transcript buffer, clear, and insert-into-field
/// buttons. Language can be switched between English and Arabic.
class DictationPanel extends StatelessWidget {
  final DictationController controller;
  final List<DictationInsertTarget> targets;

  const DictationPanel({super.key, required this.controller, required this.targets});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final transcript = controller.transcript;
        final listening = controller.listening;
        final error = controller.error;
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
              Text(l10n.dictation_title,
                  style: const TextStyle(
                      color: AppColors.textPrimary, fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 2),
              Text(l10n.dictation_hint,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              const SizedBox(height: 2),
              Text(
                  controller.localeId == 'ar_SA'
                      ? l10n.dictation_commandsHintAr
                      : l10n.dictation_commandsHintEn,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: controller.toggle,
                    icon: Icon(listening ? Icons.mic_off : Icons.mic, size: 18),
                    label: Text(listening ? l10n.dictation_stop : l10n.dictation_start),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: listening ? AppColors.danger : null,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: transcript.isEmpty ? null : controller.clear,
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: Text(l10n.dictation_clear),
                  ),
                  ToggleButtons(
                    isSelected: [
                      controller.localeId == 'en_US',
                      controller.localeId == 'ar_SA',
                    ],
                    onPressed: (i) => controller.setLocaleId(i == 0 ? 'en_US' : 'ar_SA'),
                    borderRadius: BorderRadius.circular(8),
                    constraints: const BoxConstraints(minHeight: 36, minWidth: 48),
                    children: const [Text('EN'), Text('عربي')],
                  ),
                ],
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error == DictationError.unavailable
                      ? l10n.dictation_unavailable
                      : l10n.dictation_failed,
                  style: const TextStyle(color: AppColors.danger, fontSize: 12),
                ),
              ],
              if (transcript.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  // Follow the dictation language (not the app's), so Arabic
                  // dictation right-aligns even when the UI is English.
                  child: Text(transcript,
                      textDirection: controller.localeId == 'ar_SA'
                          ? TextDirection.rtl
                          : TextDirection.ltr,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in targets)
                      OutlinedButton(
                        onPressed: () => t.onInsert(transcript),
                        child: Text(l10n.dictation_insertInto(t.label),
                            style: const TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
