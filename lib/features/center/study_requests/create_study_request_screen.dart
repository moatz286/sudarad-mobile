import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/api/study_requests_api.dart';
import '../../../core/constants/modality_subtypes.dart';
import '../../../core/models/study_request.dart';
import '../../../core/services/ocr_service.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/qr_scanner_screen.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Generates a client-side accession code (`ACC-XXXXXXXX`) since the
/// backend's `StudyRequest` model has no dedicated accession-number column
/// — it's prepended into the free-text `notes` field instead (see
/// [StudyRequestsApi.create]) and later matched against on DICOM receive.
String generateAccessionCode() {
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final rand = Random.secure();
  final code = List.generate(8, (_) => chars[rand.nextInt(chars.length)]).join();
  return 'ACC-$code';
}

/// Form to create a new study request: patient/clinical info plus optional
/// OCR-assisted autofill from a photographed ID document (via [OcrService]).
///
/// A photo of today's payment receipt is required: the backend reads it, the
/// receipt must show today's date (Khartoum), and the request's price is the
/// amount on it — pre-filled from the scan and confirmed by the user.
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
  final _priceController = TextEditingController();
  final _guardianRelationshipController = TextEditingController();

  final _api = StudyRequestsApi();
  Modality _modality = Modality.ct;
  String? _modalitySubtype;
  String? _patientGender;
  PatientIdType _patientIdType = PatientIdType.nationalId;
  File? _requestImage;
  File? _patientDoc;
  File? _receipt;
  ReceiptScan? _receiptScan;
  bool _scanningReceipt = false;
  String? _receiptError;
  bool _submitting = false;
  String? _error;

  bool _scanningPatientDoc = false;
  bool _patientIdFromOcr = false;
  bool _priceFromOcr = false;
  bool _nameFromOcr = false;
  bool _ageFromOcr = false;
  bool _genderFromOcr = false;
  bool _fromQr = false;

  @override
  void initState() {
    super.initState();
    _patientIdController.addListener(() {
      if (_patientIdFromOcr) setState(() => _patientIdFromOcr = false);
    });
    _priceController.addListener(() {
      if (_priceFromOcr) setState(() => _priceFromOcr = false);
    });
    _patientNameController.addListener(() {
      if (_nameFromOcr) setState(() => _nameFromOcr = false);
    });
    _patientAgeController.addListener(() {
      if (_ageFromOcr) setState(() => _ageFromOcr = false);
    });
  }

  @override
  void dispose() {
    _patientNameController.dispose();
    _patientIdController.dispose();
    _patientAgeController.dispose();
    _clinicalDataController.dispose();
    _clinicalQuestionController.dispose();
    _notesController.dispose();
    _priceController.dispose();
    _guardianRelationshipController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ValueChanged<File?> onPicked, {required ImageSource source}) async {
    if (source == ImageSource.camera) {
      final granted = await PermissionService.ensureCamera();
      if (!granted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.createStudyRequest_cameraPermissionRequired)),
          );
        }
        return;
      }
    }
    final picker = ImagePicker();
    final photo = await picker.pickImage(source: source, imageQuality: 80);
    if (photo != null) onPicked(File(photo.path));
  }

  Future<void> _chooseImageSource(ValueChanged<File?> onPicked) async {
    final l10n = AppLocalizations.of(context)!;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded, color: AppColors.textPrimary),
              title: Text(l10n.createStudyRequest_takePhoto, style: const TextStyle(color: AppColors.textPrimary)),
              onTap: () => Navigator.of(context).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: AppColors.textPrimary),
              title: Text(l10n.createStudyRequest_chooseFromGallery, style: const TextStyle(color: AppColors.textPrimary)),
              onTap: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source != null) await _pickImage(onPicked, source: source);
  }

  Future<void> _pickPatientDoc() async {
    await _chooseImageSource((f) => setState(() => _patientDoc = f));
    final file = _patientDoc;
    if (file == null) return;
    setState(() => _scanningPatientDoc = true);
    try {
      final results = await Future.wait([
        OcrService.scanQrCode(file),
        OcrService.recognizeText(file),
      ]);
      final qrValue = results[0];
      final text = results[1]!;

      // Prefer the QR code's National Number when present — it's immune to
      // the blur/rotation/bidi-text issues that can garble the OCR'd number.
      final patientId = qrValue ?? OcrService.extractPatientId(text);
      if (patientId != null && _patientIdController.text.trim().isEmpty && mounted) {
        _patientIdController.text = patientId;
        setState(() => _patientIdFromOcr = true);
      }
      final name = OcrService.extractName(text);
      if (name != null && _patientNameController.text.trim().isEmpty && mounted) {
        // National ID / civil registration documents print the name in
        // Arabic only (unlike passports, which also print it in Latin) —
        // romanize it to an English spelling for the Patient Name field.
        var displayName = name;
        if (OcrService.isArabicText(name)) {
          try {
            displayName = await OcrService.romanizeText(name);
          } catch (_) {
            // Romanization is best-effort; fall back to the Arabic name.
          }
        }
        if (mounted) {
          _patientNameController.text = displayName;
          setState(() => _nameFromOcr = true);
        }
      }
      final age = OcrService.extractAge(text);
      if (age != null && _patientAgeController.text.trim().isEmpty && mounted) {
        _patientAgeController.text = age.toString();
        setState(() => _ageFromOcr = true);
      }
      final gender = OcrService.extractGender(text);
      if (gender != null && _patientGender == null && mounted) {
        setState(() {
          _patientGender = gender;
          _genderFromOcr = true;
        });
      }
    } catch (_) {
      // OCR is best-effort; leave the field for manual entry on failure.
    } finally {
      if (mounted) setState(() => _scanningPatientDoc = false);
    }
  }

  Future<void> _pickRequestImage() =>
      _chooseImageSource((f) => setState(() => _requestImage = f));

  void _clearReceipt() {
    setState(() {
      _receipt = null;
      _receiptScan = null;
      _receiptError = null;
      if (_priceFromOcr) _priceController.clear();
      _priceFromOcr = false;
    });
  }

  /// Reads the receipt as soon as it is chosen so a wrong or old receipt is
  /// caught immediately; the backend repeats the date check on submit.
  Future<void> _pickReceipt() async {
    File? picked;
    await _chooseImageSource((f) => picked = f);
    final file = picked;
    if (file == null) return;
    setState(() {
      _receipt = file;
      _receiptScan = null;
      _receiptError = null;
      _scanningReceipt = true;
    });
    try {
      final scan = await _api.scanReceipt(file);
      if (!mounted) return;
      setState(() {
        _receiptScan = scan;
        final suggested = scan.suggestedAmount;
        if (scan.isFromToday && suggested != null) {
          _priceController.text = suggested.toString();
          _priceFromOcr = true;
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _receiptError = extractApiErrorMessage(
              e,
              fallback: AppLocalizations.of(context)!.createStudyRequest_receiptScanFailed,
            ));
      }
    } finally {
      if (mounted) setState(() => _scanningReceipt = false);
    }
  }

  Future<void> _scanQr() async {
    final l10n = AppLocalizations.of(context)!;
    final granted = await PermissionService.ensureCamera();
    if (!mounted) return;
    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.createStudyRequest_cameraPermissionRequired)),
      );
      return;
    }
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (code == null || !mounted) return;

    try {
      final result = await _api.qrLookup(code);
      if (!mounted) return;
      setState(() {
        _patientIdController.text = result.patientId;
        _patientNameController.text = result.patientName;
        if (result.patientAge != null) {
          _patientAgeController.text = result.patientAge.toString();
        }
        if (result.patientGender != null) {
          // The registry returns lowercase ('male'/'female'), but this
          // screen's gender dropdown items are uppercase — assigning the
          // raw value crashes DropdownButtonFormField with "should be
          // exactly one item with this value".
          _patientGender = result.patientGender!.toUpperCase();
        }
        _patientIdType = result.patientIdType;
        if (result.guardianRelationship != null) {
          _guardianRelationshipController.text = result.guardianRelationship!;
        }
        _fromQr = true;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.createStudyRequest_qrLookupFailed)),
        );
      }
    }
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_formKey.currentState!.validate()) return;
    if (_receipt == null) {
      setState(() => _error = l10n.createStudyRequest_receiptRequiredError);
      return;
    }
    if (_receiptScan?.isFromToday != true) {
      setState(() => _error = l10n.createStudyRequest_receiptDateError);
      return;
    }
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
        patientIdType: _patientIdType,
        guardianRelationship: _patientIdType == PatientIdType.guardianId
            ? _guardianRelationshipController.text.trim()
            : null,
        modality: _modality,
        modalitySubtype: _modalitySubtype,
        clinicalData: _clinicalDataController.text.trim(),
        clinicalQuestion: _clinicalQuestionController.text.trim(),
        accessionCode: accessionCode,
        notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        price: num.parse(_priceController.text.trim()),
        receipt: _receipt!,
        requestImage: _requestImage,
        patientDoc: _patientDoc,
      );

      if (!mounted) return;
      await _showSuccessDialog(accessionCode);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      // Server rejections (e.g. a receipt that is not dated today) say why.
      setState(() => _error = extractApiErrorMessage(
            e,
            fallback: AppLocalizations.of(context)!.createStudyRequest_createError,
          ));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showSuccessDialog(String accessionCode) {
    final l10n = AppLocalizations.of(context)!;
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: AppColors.success),
            const SizedBox(width: 8),
            Expanded(child: Text(l10n.createStudyRequest_successTitle)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.createStudyRequest_successMessage,
              style: const TextStyle(color: AppColors.textSecondary),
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
                SnackBar(content: Text(l10n.createStudyRequest_copiedToClipboard)),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: Text(l10n.common_copy),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.common_done),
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
      appBar: AppBar(title: Text(l10n.createStudyRequest_title)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: Form(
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
            _sectionTitle(l10n.common_patientInformation),
            OutlinedButton.icon(
              onPressed: _scanQr,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: Text(l10n.createStudyRequest_scanQrButton),
            ),
            if (_fromQr) ...[
              const SizedBox(height: 4),
              Text(l10n.createStudyRequest_detectedFromQr,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _patientNameController,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.createStudyRequest_patientNameRequiredLabel),
              validator: (v) => (v == null || v.trim().isEmpty) ? l10n.createStudyRequest_patientNameRequiredError : null,
            ),
            if (_nameFromOcr) ...[
              const SizedBox(height: 4),
              Text(l10n.createStudyRequest_detectedFromPhoto,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _patientIdController,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.common_patientId),
            ),
            if (_patientIdFromOcr) ...[
              const SizedBox(height: 4),
              Text(l10n.createStudyRequest_detectedFromPhoto,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _patientAgeController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: InputDecoration(labelText: l10n.common_age),
                  ),
                ),
                const SizedBox(width: AppTheme.gap),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    // initialValue is only read on first build — keying on
                    // the value re-creates the field when OCR/QR autofill
                    // sets the gender programmatically, so it's displayed.
                    key: ValueKey('gender-$_patientGender'),
                    initialValue: _patientGender,
                    dropdownColor: AppColors.surface,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: InputDecoration(labelText: l10n.common_gender),
                    items: [
                      DropdownMenuItem(value: 'MALE', child: Text(l10n.common_male)),
                      DropdownMenuItem(value: 'FEMALE', child: Text(l10n.common_female)),
                    ],
                    onChanged: (v) => setState(() {
                      _patientGender = v;
                      _genderFromOcr = false;
                    }),
                  ),
                ),
              ],
            ),
            if (_ageFromOcr || _genderFromOcr) ...[
              const SizedBox(height: 4),
              Text(l10n.createStudyRequest_detectedFromPhoto,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<PatientIdType>(
              key: ValueKey('idType-$_patientIdType'),
              initialValue: _patientIdType,
              dropdownColor: AppColors.surface,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.common_patientIdType),
              items: PatientIdType.values
                  .map((t) => DropdownMenuItem(value: t, child: Text(t.label(l10n))))
                  .toList(),
              onChanged: (v) => setState(() => _patientIdType = v ?? PatientIdType.nationalId),
            ),
            if (_patientIdType == PatientIdType.guardianId) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _guardianRelationshipController,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(labelText: l10n.common_guardianRelationship),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? l10n.createStudyRequest_guardianRelationshipRequiredError
                    : null,
              ),
            ],
            const SizedBox(height: 24),
            _sectionTitle(l10n.createStudyRequest_scanInfoSection),
            Wrap(
              spacing: 8,
              children: Modality.values.map((m) {
                final selected = _modality == m;
                return ChoiceChip(
                  label: Text(m.label(l10n)),
                  selected: selected,
                  onSelected: (_) => setState(() {
                    _modality = m;
                    // Subtype options are modality-specific — drop a stale
                    // pick from the previously selected modality.
                    _modalitySubtype = null;
                  }),
                  selectedColor: AppColors.primary.withValues(alpha: 0.25),
                  labelStyle: TextStyle(color: selected ? AppColors.primary : AppColors.textSecondary),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _modalitySubtype,
              dropdownColor: AppColors.surface,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.createStudyRequest_subModalityLabel),
              items: (modalitySubtypes[_modality.toJson()] ?? const [])
                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                  .toList(),
              onChanged: (v) => setState(() => _modalitySubtype = v),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _priceController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.createStudyRequest_priceRequiredLabel),
              validator: (v) {
                final amount = num.tryParse((v ?? '').trim());
                return (amount == null || amount <= 0) ? l10n.createStudyRequest_priceRequiredError : null;
              },
            ),
            if (_priceFromOcr) ...[
              const SizedBox(height: 4),
              Text(l10n.createStudyRequest_priceFromReceiptHint,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _clinicalDataController,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.createStudyRequest_clinicalDataRequiredLabel),
              validator: (v) => (v == null || v.trim().isEmpty) ? l10n.createStudyRequest_clinicalDataRequiredError : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _clinicalQuestionController,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.createStudyRequest_clinicalQuestionRequiredLabel),
              validator: (v) => (v == null || v.trim().isEmpty) ? l10n.createStudyRequest_clinicalQuestionRequiredError : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesController,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.common_notes),
            ),
            const SizedBox(height: 24),
            _sectionTitle(l10n.common_patientIdDocument),
            Text(l10n.createStudyRequest_patientDocHint,
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 8),
            _AttachmentPicker(
              file: _patientDoc,
              placeholderIcon: Icons.badge_outlined,
              placeholderText: l10n.createStudyRequest_tapToAdd,
              scanning: _scanningPatientDoc,
              onPick: _pickPatientDoc,
              onRemove: () => setState(() => _patientDoc = null),
            ),
            const SizedBox(height: 24),
            _sectionTitle(l10n.createStudyRequest_referralSection),
            Text(l10n.createStudyRequest_referralHint,
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 8),
            _AttachmentPicker(
              file: _requestImage,
              placeholderIcon: Icons.camera_alt_rounded,
              placeholderText: l10n.createStudyRequest_tapToAdd,
              onPick: _pickRequestImage,
              onRemove: () => setState(() => _requestImage = null),
            ),
            const SizedBox(height: 24),
            _sectionTitle('${l10n.createStudyRequest_receiptSection} *'),
            Text(l10n.createStudyRequest_receiptHint,
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 8),
            _AttachmentPicker(
              file: _receipt,
              placeholderIcon: Icons.receipt_long_rounded,
              placeholderText: l10n.createStudyRequest_tapToAdd,
              scanning: _scanningReceipt,
              onPick: _pickReceipt,
              onRemove: _clearReceipt,
            ),
            if (_scanningReceipt) ...[
              const SizedBox(height: 8),
              Text(l10n.createStudyRequest_receiptScanning,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ],
            if (_receiptError != null) ...[
              const SizedBox(height: 8),
              Text(_receiptError!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
            ],
            if (_receiptScan != null && _receiptScan!.isFromToday) ...[
              const SizedBox(height: 8),
              Row(children: [
                const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(l10n.createStudyRequest_receiptDateOk(_receiptScan!.todayMatch!),
                      style: const TextStyle(color: AppColors.success, fontSize: 12)),
                ),
              ]),
            ],
            if (_receiptScan != null && !_receiptScan!.isFromToday) ...[
              const SizedBox(height: 8),
              Text(
                _receiptScan!.dates.isEmpty
                    ? l10n.createStudyRequest_receiptDateMissing
                    : l10n.createStudyRequest_receiptDateOld(_receiptScan!.dates.join(', ')),
                style: const TextStyle(color: AppColors.danger, fontSize: 12),
              ),
            ],
            if (_receiptScan != null && _receiptScan!.isFromToday && _receiptScan!.amountCandidates.length > 1) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(l10n.createStudyRequest_receiptAmountsFound,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  for (final c in _receiptScan!.amountCandidates)
                    ActionChip(
                      label: Text(c.toString()),
                      onPressed: () => setState(() {
                        _priceController.text = c.toString();
                        _priceFromOcr = true;
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: (_submitting || _scanningReceipt) ? null : _submit,
              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              child: _submitting
                  ? const SizedBox(
                      width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(l10n.createStudyRequest_submitButton),
            ),
          ],
        ),
      )),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(title, style: const TextStyle(color: AppColors.textPrimary, fontSize: 15, fontWeight: FontWeight.w700)),
      );
}

class _AttachmentPicker extends StatelessWidget {
  final File? file;
  final IconData placeholderIcon;
  final String placeholderText;
  final bool scanning;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  const _AttachmentPicker({
    required this.file,
    required this.placeholderIcon,
    required this.placeholderText,
    this.scanning = false,
    required this.onPick,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (file == null) {
      return GestureDetector(
        onTap: onPick,
        child: Container(
          height: 120,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: AppColors.border),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(placeholderIcon, color: AppColors.textSecondary),
                const SizedBox(height: 6),
                Text(placeholderText, style: const TextStyle(color: AppColors.textSecondary)),
              ],
            ),
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.cardRadius - 6),
            child: Image.file(file!, width: 64, height: 64, fit: BoxFit.cover),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              file!.path.split('/').last,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
            ),
          ),
          if (scanning) ...[
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
          ],
          TextButton(onPressed: onPick, child: Text(l10n.createStudyRequest_replace)),
          IconButton(
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded, color: AppColors.danger),
          ),
        ],
      ),
    );
  }
}
