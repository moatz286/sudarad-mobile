import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/dicom_scan.dart';
import '../../l10n/generated/app_localizations.dart';

/// Renders the list of [UsbStudyGroup]s found by a scan (USB import or
/// device .zip import) as selectable cards, each with a per-group "Upload"
/// action, plus an "Upload selected" button for the checked ones. Shared
/// between usb_import_screen.dart and device_upload_screen.dart so the two
/// scan sources present identically.
class DicomStudyGroupList extends StatelessWidget {
  final List<UsbStudyGroup> groups;
  final Set<String> selected;
  final ValueChanged<String> onToggleSelected;
  final ValueChanged<UsbStudyGroup> onUpload;
  final VoidCallback onUploadSelected;

  const DicomStudyGroupList({
    super.key,
    required this.groups,
    required this.selected,
    required this.onToggleSelected,
    required this.onUpload,
    required this.onUploadSelected,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...groups.map((group) {
          final isSelected = selected.contains(group.directoryPath);
          return Padding(
            padding: const EdgeInsets.only(bottom: AppTheme.gap),
            child: Container(
              padding: const EdgeInsets.all(AppTheme.spacing),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Checkbox(
                    value: isSelected,
                    onChanged: (_) => onToggleSelected(group.directoryPath),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          group.patientName ?? group.directoryPath.split('/').last,
                          style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                            group.modality != null
                                ? l10n.usbImport_filesCountWithModality(group.filePaths.length, group.modality!)
                                : l10n.usbImport_filesCount(group.filePaths.length),
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => onUpload(group),
                    child: Text(l10n.usbImport_upload),
                  ),
                ],
              ),
            ),
          );
        }),
        if (groups.isNotEmpty) ...[
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: selected.isEmpty ? null : onUploadSelected,
            child: Text(l10n.usbImport_uploadSelectedCount(selected.length)),
          ),
        ],
      ],
    );
  }
}
