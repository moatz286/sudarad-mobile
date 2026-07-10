import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/api/study_requests_api.dart';
import '../../../core/models/study_request.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';

String generateAccessionCode() {
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final rand = Random.secure();
  final code = List.generate(8, (_) => chars[rand.nextInt(chars.length)]).join();
  return 'ACC-$code';
}

class CreateStudyRequestScreen extends StatefulWidget {
  const CreateStudyRequestScreen({super.key});

  @override
  State<CreateStudyRequestScreen> createState() => _CreateStudyRequestScreenState();
}

class _CreateStudyRequestScreenState extends State<CreateStudyRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  final _patientNameController = TextEditingController();
  final _patientIdController = TextEditingController();
  final _patientAgeController = TextEditingController();
  final _clinicalDataController = TextEditingController();
  final _clinicalQuestionController = TextEditingController();
  final _notesController = TextEditingController();

  final _api = StudyRequestsApi();
  Modality _modality = Modality.ct;
  String? _patientGender;
  File? _requestImage;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _patientNameController.dispose();
    _patientIdController.dispose();
    _patientAgeController.dispose();
    _clinicalDataController.dispose();
    _clinicalQuestionController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _captureImage() async {
    final granted = await PermissionService.ensureCamera();
    if (!granted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Camera permission is required to capture an image')),
        );
      }
      return;
    }
    final picker = ImagePicker();
    final photo = await picker.pickImage(source: ImageSource.camera, imageQuality: 80);
    if (photo != null) {
      setState(() => _requestImage = File(photo.path));
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    final accessionCode = generateAccessionCode();

    try {
      await _api.create(
        patientName: _patientNameController.text.trim(),
        patientId: _patientIdController.text.trim().isEmpty ? null : _patientIdController.text.trim(),
        patientAge: int.tryParse(_patientAgeController.text.trim()),
        patientGender: _patientGender,
        modality: _modality,
        clinicalData: _clinicalDataController.text.trim(),
        clinicalQuestion: _clinicalQuestionController.text.trim(),
        accessionCode: accessionCode,
        notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        requestImage: _requestImage,
      );

      if (!mounted) return;
      await _showSuccessDialog(accessionCode);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _error = 'Failed to create study request. Please try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showSuccessDialog(String accessionCode) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: AppColors.success),
            SizedBox(width: 8),
            Text('Study request created'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Give this accession number to the technician — they will enter it at the scanner console.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
              ),
              child: Text(
                accessionCode,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.cyan,
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                  letterSpacing: 1.5,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: accessionCode));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Copied to clipboard')),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Copy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('New Study Request')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppTheme.spacing),
          children: [
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
                ),
                child: Text(_error!, style: const TextStyle(color: AppColors.danger)),
              ),
              const SizedBox(height: 16),
            ],
            _sectionTitle('Patient information'),
            TextFormField(
              controller: _patientNameController,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Patient name *'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Patient name is required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _patientIdController,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Patient ID'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _patientAgeController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: const InputDecoration(labelText: 'Age'),
                  ),
                ),
                const SizedBox(width: AppTheme.gap),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _patientGender,
                    dropdownColor: AppColors.surface,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: const InputDecoration(labelText: 'Gender'),
                    items: const [
                      DropdownMenuItem(value: 'MALE', child: Text('Male')),
                      DropdownMenuItem(value: 'FEMALE', child: Text('Female')),
                    ],
                    onChanged: (v) => setState(() => _patientGender = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            _sectionTitle('Scan information'),
            Wrap(
              spacing: 8,
              children: Modality.values.map((m) {
                final selected = _modality == m;
                return ChoiceChip(
                  label: Text(m.label),
                  selected: selected,
                  onSelected: (_) => setState(() => _modality = m),
                  selectedColor: AppColors.primary.withValues(alpha: 0.25),
                  labelStyle: TextStyle(color: selected ? AppColors.primary : AppColors.textSecondary),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _clinicalDataController,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Clinical data *'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Clinical data is required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _clinicalQuestionController,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Clinical question *'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Clinical question is required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesController,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Notes'),
            ),
            const SizedBox(height: 24),
            _sectionTitle('Supporting image'),
            GestureDetector(
              onTap: _captureImage,
              child: Container(
                height: 140,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  border: Border.all(color: AppColors.border),
                ),
                child: _requestImage == null
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.camera_alt_rounded, color: AppColors.textSecondary),
                            SizedBox(height: 6),
                            Text('Tap to capture', style: TextStyle(color: AppColors.textSecondary)),
                          ],
                        ),
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                        child: Image.file(_requestImage!, fit: BoxFit.cover, width: double.infinity),
                      ),
              ),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: _submitting ? null : _submit,
              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              child: _submitting
                  ? const SizedBox(
                      width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Create study request'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(title, style: const TextStyle(color: AppColors.textPrimary, fontSize: 15, fontWeight: FontWeight.w700)),
      );
}
