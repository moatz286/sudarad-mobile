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

  static const _categories = [
    (TicketCategory.upload, Icons.cloud_upload_outlined, 'Upload'),
    (TicketCategory.scannerAgent, Icons.memory_rounded, 'Scanner/Agent'),
    (TicketCategory.dicomViewer, Icons.image_outlined, 'DICOM Viewer'),
    (TicketCategory.account, Icons.person_outline_rounded, 'Account'),
    (TicketCategory.report, Icons.description_outlined, 'Report'),
    (TicketCategory.billing, Icons.receipt_long_outlined, 'Billing'),
    (TicketCategory.training, Icons.school_outlined, 'Training'),
    (TicketCategory.other, Icons.help_outline_rounded, 'Other'),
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
        const SnackBar(content: Text('Please provide a title and describe the issue (min 20 characters).')),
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
          const SnackBar(content: Text('Failed to submit ticket. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _slaTimeFor(TicketPriority priority) => switch (priority) {
        TicketPriority.urgent => '2 hours',
        TicketPriority.high => '4 hours',
        TicketPriority.normal => '8 hours',
        TicketPriority.low => '24 hours',
      };

  void _showCreatedDialog(SupportTicket ticket) {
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
                ScaffoldMessenger.of(dialogContext).showSnackBar(const SnackBar(content: Text('Copied')));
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
              "We'll respond within ${_slaTimeFor(ticket.priority)}.",
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              launchUrl(
                Uri.parse('https://wa.me/?text=${Uri.encodeComponent('Hi, I need help with ticket ${ticket.ticketNumber}')}'),
                mode: LaunchMode.externalApplication,
              );
            },
            child: const Text('Also message on WhatsApp'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              context.pop();
              context.push('/support/tickets/${ticket.id}');
            },
            child: const Text('View Ticket'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('New Support Request')),
      body: ListView(
        padding: const EdgeInsets.all(AppTheme.spacing),
        children: [
          const Text('Category', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.1,
            children: _categories.map((c) {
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
          const Text('Priority', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: TicketPriority.values.map((p) {
              final selected = _priority == p;
              return ChoiceChip(
                label: Text(p.label),
                selected: selected,
                onSelected: (_) => setState(() => _priority = p),
              );
            }).toList(),
          ),
          if (_priority == TicketPriority.urgent)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('⚠ This will alert support immediately', style: TextStyle(color: AppColors.amber, fontSize: 12)),
            ),
          const SizedBox(height: 20),
          TextField(
            controller: _titleController,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: const InputDecoration(labelText: 'Title'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _descriptionController,
            maxLines: 5,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: const InputDecoration(labelText: 'Description', alignLabelWithHint: true),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => _pickImage(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined, size: 18),
                label: const Text('Camera'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _pickImage(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: const Text('Gallery'),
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
            child: const Row(
              children: [
                Icon(Icons.info_outline_rounded, color: AppColors.textMuted, size: 16),
                SizedBox(width: 8),
                Expanded(
                  child: Text('App logs will be auto-attached to help diagnose faster', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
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
                : const Text('Submit Request'),
          ),
        ],
      ),
    );
  }
}
