import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../../core/widgets/confirm_action.dart';
import '../../../core/widgets/report_privacy_notice.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/api/doctor_consult_api.dart';
import '../../../core/api/reports_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/models/report.dart';
import '../../../core/models/study.dart';
import '../../../core/models/user.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

// The report itself is a facsimile of a printed document — deliberately
// fixed paper colors regardless of the app's own dark theme, both for the
// in-app preview and the PDF captured from it (same widget either way).
// Not AppColors.textPrimary/textMuted/border/surface — those are near-white
// text and a dark card background meant for the dark app chrome, which
// would be unreadable (or invisible) against a white page.
const _kReportText = Color(0xFF0F172A);
const _kReportMuted = Color(0xFF64748B);
const _kReportBorder = Color(0xFFE2E8F0);

/// Read-only report view shared across roles: renders the report content,
/// generates/shares a PDF with an embedded QR code (viewer link) rendered
/// to an image via [ui.PictureRecorder], and links into the doctor-consult
/// thread for the report.
class ReportDetailScreen extends ConsumerStatefulWidget {
  final String reportId;

  const ReportDetailScreen({super.key, required this.reportId});

  @override
  ConsumerState<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends ConsumerState<ReportDetailScreen> {
  final _reportsApi = ReportsApi();
  final _studiesApi = StudiesApi();
  final _doctorConsultApi = DoctorConsultApi();

  final _documentKey = GlobalKey();

  Report? _report;
  Study? _study;
  bool _loading = true;
  String? _error;
  bool _approving = false;
  bool _printing = false;

  // _printReport awaits this (if still in flight) before capturing the
  // report widget, so a print tapped right after opening the screen
  // doesn't snapshot the QR codes mid-load.
  Future<void>? _qrUrlsFuture;

  String? _viewerQrUrl;
  String? _consultUrl;
  bool _loadingUrls = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final report = await _reportsApi.getById(widget.reportId);
      final study = await _studiesApi.getById(report.studyId);
      if (!mounted) return;
      setState(() {
        _report = report;
        _study = study;
        _loading = false;
      });
      _qrUrlsFuture = _loadQrUrls(report, study);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.sharedReportDetail_loadFailed);
        _loading = false;
      });
    }
  }

  Future<void> _loadQrUrls(Report report, Study study) async {
    setState(() => _loadingUrls = true);
    final results = await Future.wait([
      _studiesApi.viewerQrUrl(study.id).catchError((_) => ''),
      _doctorConsultApi.getConsultUrl(report.id).catchError((_) => ''),
    ]);
    if (!mounted) return;
    setState(() {
      _viewerQrUrl = results[0].isNotEmpty ? results[0] : null;
      _consultUrl = results[1].isNotEmpty ? results[1] : null;
      _loadingUrls = false;
    });
  }

  Future<void> _approve() async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await confirmAction(
      context,
      title: l10n.confirm_approveReportTitle,
      message: l10n.confirm_approveReportBody,
      confirmLabel: l10n.confirm_approveReportAction,
    );
    if (!ok || !mounted) return;
    setState(() => _approving = true);
    try {
      final updated = await _reportsApi.approve(widget.reportId);
      if (!mounted) return;
      setState(() {
        _report = updated;
        _approving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.sharedReportDetail_approvedSnackbar)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _approving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.sharedReportDetail_approveFailedSnackbar)),
      );
    }
  }

  Future<void> _printReport() async {
    setState(() => _printing = true);
    try {
      // Both the QR codes (fetched async in _loadQrUrls) and the
      // signature (an Image.network) can still be loading when this is
      // tapped — capturing before either resolves is exactly what
      // produced a report with blank QR codes and no signature. Wait for
      // the QR fetch, explicitly precache the signature so its bytes are
      // decoded and ready, then give the tree one more frame to actually
      // paint it before snapshotting.
      await _qrUrlsFuture;
      final signatureUrl = _report?.radiologistSignatureUrl;
      if (signatureUrl != null && mounted) {
        await precacheImage(NetworkImage(signatureUrl), context);
      }
      await WidgetsBinding.instance.endOfFrame;

      final boundary =
          _documentKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final pngBytes = byteData!.buffer.asUint8List();

      final doc = pw.Document();
      const pageFormat = PdfPageFormat.a4;
      const margin = 16.0;
      final contentWidth = pageFormat.width - margin * 2;
      final contentHeight = pageFormat.height - margin * 2;

      // A single pw.Image scaled to full page width (fit: fitWidth) came out
      // taller than one page for any report of normal length, and pw.Page
      // doesn't paginate an oversized child — it centers it in the content
      // area and silently crops whatever falls outside, which cut the
      // header off the top and the QR/attestation/footer off the bottom.
      // Slicing the capture ourselves into one image per page-height chunk
      // (still each at full page width) is the only way to keep it at full
      // width AND not lose content once a report is taller than one page.
      final decoded = img.decodePng(pngBytes)!;
      final scale = contentWidth / decoded.width;
      final sliceHeightPx = (contentHeight / scale).floor().clamp(1, decoded.height);

      var y = 0;
      while (y < decoded.height) {
        final sliceHeight = (decoded.height - y) < sliceHeightPx ? (decoded.height - y) : sliceHeightPx;
        final slice = img.copyCrop(decoded, x: 0, y: y, width: decoded.width, height: sliceHeight);
        final pdfImage = pw.MemoryImage(img.encodePng(slice));
        doc.addPage(
          pw.Page(
            pageFormat: pageFormat,
            margin: const pw.EdgeInsets.all(margin),
            build: (context) => pw.Image(pdfImage, width: contentWidth),
          ),
        );
        y += sliceHeight;
      }
      final pdfBytes = await doc.save();
      await Printing.layoutPdf(
        onLayout: (_) async => Uint8List.fromList(pdfBytes),
        name: _pdfFileName(),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.sharedReportDetail_printFailedSnackbar),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  String _pdfFileName() {
    final patientName = _report?.patientName ?? _study?.patientName;
    final safeName = (patientName != null && patientName.trim().isNotEmpty)
        ? patientName
              .trim()
              .replaceAll(RegExp(r'[^\w\s-]'), '')
              .replaceAll(RegExp(r'\s+'), '_')
        : AppLocalizations.of(context)!.sharedReportDetail_reportFilenameFallback;
    final date = KhartoumDateFormat(
      'yyyyMMdd',
    ).format(_report?.createdAt ?? DateTime.now());
    return '${safeName}_$date.pdf';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final role = ref.watch(authProvider).user?.role;
    return Scaffold(
      backgroundColor: AppColors.surfaceAlt,
      appBar: AppBar(
        title: Text(l10n.sharedReportDetail_appBarTitle),
        actions: [
          if (!_loading && _error == null)
            IconButton(
              tooltip: l10n.sharedReportDetail_printSaveTooltip,
              onPressed: _printing ? null : _printReport,
              icon: _printing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.print_outlined),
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
          : _buildBody(role)),
    );
  }

  Widget _buildBody(UserRole? role) {
    final l10n = AppLocalizations.of(context)!;
    final report = _report!;
    final study = _study;
    final canApprove =
        role == UserRole.medicalCenterAdmin &&
        report.status == ReportStatus.final_ &&
        report.approvedAt == null;
    // Ownership is authoritatively enforced server-side (POST :id/amend
    // 403s otherwise) — this just decides whether to show the button. A
    // radiologist only realistically reaches a FINAL report of their own
    // through the app's own report-list/study flows anyway.
    final canAmend = role == UserRole.radiologist && report.status == ReportStatus.final_;

    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        RepaintBoundary(
          key: _documentKey,
          child: _buildDocument(report, study),
        ),
        if (canApprove) ...[
          const SizedBox(height: AppTheme.spacing),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _approving ? null : _approve,
              icon: const Icon(Icons.check_circle_outline),
              label: Text(_approving ? l10n.sharedReportDetail_approvingButton : l10n.sharedReportDetail_approveButton),
            ),
          ),
        ],
        if (canAmend) ...[
          const SizedBox(height: AppTheme.spacing),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _amending ? null : _amendReport,
              icon: const Icon(Icons.edit_note_rounded),
              label: Text(l10n.sharedReportDetail_amendButton),
            ),
          ),
        ],
      ],
    );
  }

  bool _amending = false;

  Future<void> _amendReport() async {
    final l10n = AppLocalizations.of(context)!;
    final report = _report!;
    final contentController = TextEditingController(text: report.content);
    final impressionController = TextEditingController(text: report.impression ?? '');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.sharedReportDetail_amendDialogTitle),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.sharedReportDetail_amendDialogMessage,
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                const SizedBox(height: 12),
                const ReportPrivacyNotice(),
                const SizedBox(height: 12),
                TextField(
                  controller: contentController,
                  minLines: 4,
                  maxLines: 10,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(labelText: l10n.sharedReportDetail_amendContentLabel),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: impressionController,
                  minLines: 2,
                  maxLines: 5,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(labelText: l10n.sharedReportDetail_amendImpressionLabel),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.common_cancel)),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.sharedReportDetail_amendSubmit),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _amending = true);
    try {
      final amended = await _reportsApi.amend(
        report.id,
        content: contentController.text.trim(),
        impression: impressionController.text.trim(),
      );
      final submitted = await _reportsApi.submit(amended.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.sharedReportDetail_amendSuccess)));
        // Land on the new report, not the just-amended (now AMENDED-status,
        // read-only-in-spirit) original this screen was already showing.
        context.pushReplacement('/radiologist/reports/${submitted.id}');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e, fallback: l10n.sharedReportDetail_amendFailed))));
      }
    } finally {
      if (mounted) setState(() => _amending = false);
      contentController.dispose();
      impressionController.dispose();
    }
  }

  Widget _buildDocument(Report report, Study? study) {
    final l10n = AppLocalizations.of(context)!;
    final longDate = KhartoumDateFormat('MMMM d, yyyy • h:mm a');
    final statusColor = AppColors.statusColor(report.status.toJson());

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: _kReportBorder),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: Transform.rotate(
                  angle: -0.45,
                  child: Text(
                    report.status == ReportStatus.draft ? l10n.sharedReportDetail_draftWatermark : 'SUDARAD',
                    style: TextStyle(
                      color:
                          (report.status == ReportStatus.draft
                                  ? AppColors.danger
                                  : AppColors.primary)
                              .withValues(alpha: 0.08),
                      fontSize: 72,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 6,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'SUDARAD',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.sharedReportDetail_digitalRadiologyPlatform,
                          style: const TextStyle(
                            color: _kReportMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          l10n.sharedReportDetail_statusReportSuffix(StatusBadge.forStatus(report.status.toJson(), l10n).label.toUpperCase()),
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.sharedReportDetail_versionLabel(report.version),
                        style: const TextStyle(
                          color: _kReportMuted,
                          fontSize: 11,
                        ),
                      ),
                      Text(
                        longDate.format(report.createdAt),
                        style: const TextStyle(
                          color: _kReportMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const Divider(height: 32, color: _kReportBorder),

              // Patient information
              _sectionTitle(l10n.sharedReportDetail_sectionPatientInformation),
              _infoGrid([
                _infoItem(
                  l10n.common_patientName,
                  report.patientName ?? study?.patientName ?? '—',
                ),
                _infoItem(l10n.sharedReportDetail_patientIdMrn, study?.patientId ?? '—'),
                _infoItem(l10n.common_age, study?.patientAge?.toString() ?? '—'),
                _infoItem(l10n.common_gender, study?.patientGender ?? '—'),
              ]),

              if (study?.modalitySubtype != null) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    study!.modalitySubtype!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 20),
              _sectionTitle(l10n.sharedReportDetail_sectionStudyInformation),
              _infoGrid([
                _infoItem(
                  l10n.sharedReportDetail_modality,
                  report.modality ?? study?.modalityLabel(l10n) ?? '—',
                ),
                _infoItem(
                  l10n.sharedReportDetail_studyDate,
                  study != null
                      ? KhartoumDateFormat('MMM d, yyyy').format(study.createdAt)
                      : '—',
                ),
                _infoItem(l10n.sharedReportDetail_requestingCenter, report.centerName ?? '—'),
                _infoItem(
                  l10n.sharedReportDetail_priority,
                  study?.isUrgent == true ? l10n.sharedReportDetail_urgent : l10n.sharedReportDetail_routine,
                ),
              ]),
              if (study?.studyInstanceUID != null) ...[
                const SizedBox(height: 8),
                _infoItem(
                  l10n.sharedReportDetail_studyInstanceUid,
                  study!.studyInstanceUID,
                  fullWidth: true,
                ),
              ],
              if (study?.description != null &&
                  study!.description!.isNotEmpty) ...[
                const SizedBox(height: 8),
                _infoItem(
                  l10n.sharedReportDetail_clinicalIndication,
                  study.description!,
                  fullWidth: true,
                ),
              ],

              const SizedBox(height: 20),
              _sectionTitle(l10n.sharedReportDetail_sectionFindings),
              const SizedBox(height: 8),
              Text(
                report.content.isNotEmpty
                    ? report.content
                    : l10n.sharedReportDetail_noFindingsRecorded,
                style: TextStyle(
                  color: report.content.isNotEmpty
                      ? _kReportText
                      : _kReportMuted,
                  fontSize: 14,
                  height: 1.5,
                  fontStyle: report.content.isNotEmpty
                      ? FontStyle.normal
                      : FontStyle.italic,
                ),
              ),

              const SizedBox(height: 20),
              _sectionTitle(l10n.sharedReportDetail_sectionImpression),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: const Border(
                    left: BorderSide(color: AppColors.primary, width: 3),
                  ),
                ),
                child: Text(
                  (report.impression != null && report.impression!.isNotEmpty)
                      ? report.impression!
                      : l10n.sharedReportDetail_noImpressionRecorded,
                  style: TextStyle(
                    color:
                        (report.impression != null &&
                            report.impression!.isNotEmpty)
                        ? _kReportText
                        : _kReportMuted,
                    fontSize: 14,
                    height: 1.5,
                    fontStyle:
                        (report.impression != null &&
                            report.impression!.isNotEmpty)
                        ? FontStyle.normal
                        : FontStyle.italic,
                  ),
                ),
              ),

              const SizedBox(height: 24),
              _buildQrRow(),

              const Divider(height: 40, color: _kReportBorder),

              // Attestation
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (report.radiologistSignatureUrl != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.network(
                              report.radiologistSignatureUrl!,
                              height: 48,
                              errorBuilder: (context, _, _) =>
                                  const SizedBox(height: 48),
                            ),
                          )
                        else
                          Container(
                            width: 140,
                            height: 1,
                            color: _kReportBorder,
                            margin: const EdgeInsets.only(bottom: 6),
                          ),
                        Text(
                          report.radiologistName != null
                              ? l10n.common_doctorNameLabel(report.radiologistName!)
                              : l10n.sharedReportDetail_radiologistFallback,
                          style: const TextStyle(
                            color: _kReportText,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        if (report.radiologistLicenseNumber != null)
                          Text(
                            l10n.sharedReportDetail_licenseLabel(report.radiologistLicenseNumber!),
                            style: const TextStyle(
                              color: _kReportMuted,
                              fontSize: 11,
                            ),
                          ),
                        if (report.radiologistSpecialization.isNotEmpty)
                          Text(
                            report.radiologistSpecialization.join(', '),
                            style: const TextStyle(
                              color: _kReportMuted,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        l10n.sharedReportDetail_reportGeneratedVia,
                        style: const TextStyle(
                          color: _kReportMuted,
                          fontSize: 11,
                        ),
                      ),
                      Text(
                        KhartoumDateFormat('MMM d, yyyy').format(report.createdAt),
                        style: const TextStyle(
                          color: _kReportMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 20),
              const Divider(height: 1, color: _kReportBorder),
              const SizedBox(height: 12),
              Text(
                l10n.sharedReportDetail_confidentialityNotice,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _kReportMuted, fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQrRow() {
    // Each block is Expanded (rather than a plain Row child sized off a
    // hardcoded 148x148 box) so the pair never exceeds the available width —
    // on screens narrower than ~368dp two fixed 148px boxes plus the
    // surrounding padding overflowed the Row.
    final l10n = AppLocalizations.of(context)!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _qrBlock(
            l10n.sharedReportDetail_scanToViewImages,
            _viewerQrUrl,
            AppColors.primary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _qrBlock(
            l10n.sharedReportDetail_scanToContactRadiologist,
            _consultUrl,
            const Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  Widget _qrBlock(String caption, String? value, Color color) {
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.maxWidth.clamp(0, 148).toDouble();
            return Container(
              width: size,
              height: size,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _kReportBorder),
              ),
              child: _loadingUrls
                  ? const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : value != null
                  ? QrImageView(
                      data: value,
                      eyeStyle: QrEyeStyle(color: color),
                      dataModuleStyle: QrDataModuleStyle(color: color),
                    )
                  : const Center(
                      child: Icon(
                        Icons.qr_code_2_rounded,
                        color: _kReportMuted,
                        size: 36,
                      ),
                    ),
            );
          },
        ),
        const SizedBox(height: 6),
        Text(
          caption,
          textAlign: TextAlign.center,
          style: const TextStyle(color: _kReportMuted, fontSize: 11),
        ),
      ],
    );
  }

  Widget _sectionTitle(String title) => Text(
    title.toUpperCase(),
    style: const TextStyle(
      color: _kReportMuted,
      fontSize: 11,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.6,
    ),
  );

  Widget _infoGrid(List<Widget> items) {
    return Wrap(spacing: 16, runSpacing: 8, children: items);
  }

  Widget _infoItem(String label, String value, {bool fullWidth = false}) {
    return SizedBox(
      width: fullWidth ? double.infinity : 150,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: _kReportMuted, fontSize: 10),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              color: _kReportText,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
