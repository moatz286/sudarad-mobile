import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/api/support_api.dart';
import '../../../core/models/support_ticket.dart';
import '../../../core/services/log_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Support-ticket creation form: category/priority/title/description, an
/// optional photo attachment, and auto-attached device info + a recent-log
/// excerpt (via [LogService.getRecentLogs]) to help diagnose the issue.
class CreateTicketScreen extends StatefulWidget {
  const CreateTicketScreen({super.key});

  @override
  State<CreateTicketScreen> createState() => _CreateTicketScreenState();
}

class _CreateTicketScreenState extends State<CreateTicketScreen> {
  final _api = SupportApi();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  TicketCategory _category = TicketCategory.other;
  TicketPriority _priority = TicketPriority.normal;
  final List<XFile> _attachments = [];
  bool _submitting = false;

  List<(TicketCategory, IconData, String)> _categories(AppLocalizations l10n) => [
        (TicketCategory.upload, Icons.cloud_upload_outlined, l10n.createTicket_categoryUpload),
        (TicketCategory.scannerAgent, Icons.memory_rounded, l10n.createTicket_categoryScannerAgent),
        (TicketCategory.dicomViewer, Icons.image_outlined, l10n.createTicket_categoryDicomViewer),
        (TicketCategory.account, Icons.person_outline_rounded, l10n.createTicket_categoryAccount),
        (TicketCategory.report, Icons.description_outlined, l10n.createTicket_categoryReport),
        (TicketCategory.billing, Icons.receipt_long_outlined, l10n.createTicket_categoryBilling),
        (TicketCategory.training, Icons.school_outlined, l10n.createTicket_categoryTraining),
        (TicketCategory.other, Icons.help_outline_rounded, l10n.createTicket_categoryOther),
      ];

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _collectDeviceInfo() async {
    try {
      final plugin = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final info = await plugin.androidInfo;
        return {'model': info.model, 'androidVersion': info.version.release};
      }
    } catch (_) {
      // best-effort only
    }
    return {};
  }

  Future<void> _pickImage(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source, imageQuality: 80);
    if (file != null) setState(() => _attachments.add(file));
  }

  Future<void> _submit() async {
    if (_titleController.text.trim().isEmpty || _descriptionController.text.trim().length < 20) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.createTicket_provideTitleAndDescription)),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final deviceInfo = await _collectDeviceInfo();
      final appLogs = await LogService.instance.getRecentLogs(lines: 50);

      final ticket = await _api.createTicket(
        category: _category,
        priority: _priority,
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        deviceInfo: deviceInfo,
        appLogs: appLogs,
      );

      for (final file in _attachments) {
        try {
          await _api.uploadAttachment(ticket.id, file.path);
        } catch (e) {
          LogService.instance.warn('CreateTicket', 'attachment upload failed: $e');
        }
      }

      if (mounted) _showCreatedDialog(ticket);
    } catch (e) {
      LogService.instance.apiError('/support/tickets', null, e.toString());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.createTicket_failedToSubmit)),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _slaTimeFor(AppLocalizations l10n, TicketPriority priority) => switch (priority) {
        TicketPriority.urgent => l10n.createTicket_slaHours(2),
        TicketPriority.high => l10n.createTicket_slaHours(4),
        TicketPriority.normal => l10n.createTicket_slaHours(8),
        TicketPriority.low => l10n.createTicket_slaHours(24),
      };

  void _showCreatedDialog(SupportTicket ticket) {
    final l10n = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.cardRadius)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 44),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: ticket.ticketNumber));
                ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(l10n.createTicket_copied)));
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(ticket.ticketNumber,
                      style: const TextStyle(color: AppColors.textPrimary, fontSize: 22, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
                  const SizedBox(width: 8),
                  const Icon(Icons.copy_rounded, color: AppColors.textMuted, size: 16),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.createTicket_respondWithinMessage(_slaTimeFor(l10n, ticket.priority)),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              launchUrl(
                Uri.parse('https://wa.me/249907620730?text=${Uri.encodeComponent(l10n.createTicket_whatsappMessageText(ticket.ticketNumber))}'),
                mode: LaunchMode.externalApplication,
              );
            },
            child: Text(l10n.createTicket_alsoMessageWhatsapp),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              context.pop();
              context.push('/support/tickets/${ticket.id}');
            },
            child: Text(l10n.createTicket_viewTicket),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.createTicket_appBarTitle)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: ListView(
        padding: const EdgeInsets.all(AppTheme.spacing),
        children: [
          Text(l10n.createTicket_category, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.1,
            children: _categories(l10n).map((c) {
              final selected = _category == c.$1;
              return GestureDetector(
                onTap: () => setState(() => _category = c.$1),
                child: Container(
                  decoration: BoxDecoration(
                    color: selected ? AppColors.primary.withValues(alpha: 0.15) : AppColors.surface,
                    borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
                    border: Border.all(color: selected ? AppColors.primary : AppColors.border),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(c.$2, color: selected ? AppColors.primary : AppColors.textSecondary, size: 22),
                      const SizedBox(height: 6),
                      Text(c.$3, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: selected ? AppColors.primary : AppColors.textSecondary)),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),
          Text(l10n.createTicket_priority, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: TicketPriority.values.map((p) {
              final selected = _priority == p;
              return ChoiceChip(
                label: Text(p.label(l10n)),
                selected: selected,
                onSelected: (_) => setState(() => _priority = p),
              );
            }).toList(),
          ),
          if (_priority == TicketPriority.urgent)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(l10n.createTicket_urgentWarning, style: const TextStyle(color: AppColors.amber, fontSize: 12)),
            ),
          const SizedBox(height: 20),
          TextField(
            controller: _titleController,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: InputDecoration(labelText: l10n.createTicket_titleLabel),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _descriptionController,
            maxLines: 5,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: InputDecoration(labelText: l10n.createTicket_descriptionLabel, alignLabelWithHint: true),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => _pickImage(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined, size: 18),
                label: Text(l10n.createTicket_camera),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _pickImage(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: Text(l10n.createTicket_gallery),
              ),
            ],
          ),
          if (_attachments.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _attachments.map((f) => ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(File(f.path), width: 64, height: 64, fit: BoxFit.cover),
                )).toList(),
              ),
            ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: AppColors.textMuted, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(l10n.createTicket_logsAutoAttached, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            child: _submitting
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(l10n.createTicket_submitRequest),
          ),
        ],
      )),
    );
  }
}
