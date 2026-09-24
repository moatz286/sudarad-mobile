import 'package:flutter/material.dart';
import '../../l10n/generated/app_localizations.dart';
import '../models/study_request.dart';
import '../theme/app_colors.dart';

/// Shown whenever a DICOM-derived modality can't be mapped to one of the
/// backend's supported values (`Modality.fromDicomTag` returned null) and a
/// human needs to pick one before upload can proceed.
Future<Modality?> promptModality(BuildContext context) {
  return showDialog<Modality>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return SimpleDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.modalityPicker_title, style: const TextStyle(color: AppColors.textPrimary)),
        children: Modality.values
            .map((m) => SimpleDialogOption(
                  onPressed: () => Navigator.of(context).pop(m),
                  child: Text(m.label(l10n), style: const TextStyle(color: AppColors.textPrimary)),
                ))
            .toList(),
      );
    },
  );
}
