import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/models/radiologist.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';

class RadiologistProfileScreen extends StatefulWidget {
  const RadiologistProfileScreen({super.key});

  @override
  State<RadiologistProfileScreen> createState() => _RadiologistProfileScreenState();
}

class _RadiologistProfileScreenState extends State<RadiologistProfileScreen> {
  final _api = RadiologistApi();
  final _bioController = TextEditingController();
  RadiologistProfile? _profile;
  int? _availableSlots;
  bool _loading = true;
  String? _error;
  bool _saving = false;
  bool _uploadingCert = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await _api.myProfile();
      final slots = await _api.slots();
      setState(() {
        _profile = profile;
        _availableSlots = slots;
        _bioController.text = profile.bio ?? '';
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(e, fallback: 'Failed to load profile');
        _loading = false;
      });
    }
  }

  Future<void> _saveBio() async {
    setState(() => _saving = true);
    try {
      await _api.updateMyProfile({'bio': _bioController.text.trim()});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to update profile')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _uploadCertificate() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'png']);
    if (result == null || result.files.single.path == null) return;
    setState(() => _uploadingCert = true);
    try {
      await _api.uploadCertificate(result.files.single.path!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Certificate uploaded')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to upload certificate')));
      }
    } finally {
      if (mounted) setState(() => _uploadingCert = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Radiologist Profile')),
      body: _loading
          ? const LoadingShimmerList(itemCount: 3)
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.all(AppTheme.spacing),
                  children: [
                    _card('Overview', [
                      _row('License number', _profile!.licenseNumber),
                      _row('Work preference', _profile!.workPreference.name),
                      _row('Tier', _profile!.tier),
                      _row('Verified', _profile!.isVerified ? 'Yes' : 'Pending'),
                      _row('Available slots', '${_availableSlots ?? '—'}'),
                    ]),
                    const SizedBox(height: AppTheme.gap),
                    _card('Specializations', [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _profile!.specialization.isEmpty
                            ? [const Text('None listed', style: TextStyle(color: AppColors.textSecondary))]
                            : _profile!.specialization
                                .map((s) => Chip(label: Text(s), backgroundColor: AppColors.surfaceAlt))
                                .toList(),
                      ),
                    ]),
                    const SizedBox(height: AppTheme.gap),
                    _card('Bio', [
                      TextField(
                        controller: _bioController,
                        maxLines: 4,
                        style: const TextStyle(color: AppColors.textPrimary),
                        decoration: const InputDecoration(hintText: 'Tell centers about your experience...'),
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: ElevatedButton(
                          onPressed: _saving ? null : _saveBio,
                          child: _saving
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Text('Save'),
                        ),
                      ),
                    ]),
                    const SizedBox(height: AppTheme.gap),
                    OutlinedButton.icon(
                      onPressed: _uploadingCert ? null : _uploadCertificate,
                      icon: _uploadingCert
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.upload_file_rounded),
                      label: const Text('Upload certificate'),
                    ),
                  ],
                ),
    );
  }

  Widget _card(String title, List<Widget> children) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppTheme.spacing),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 130, child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 12))),
          Expanded(child: Text(value, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13))),
        ],
      ),
    );
  }
}
