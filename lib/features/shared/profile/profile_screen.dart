import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/confirm_action.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/api/auth_api.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/widgets/wallet_verification_status.dart';
import '../../../core/api/registrar_api.dart';
import '../../../core/api/users_api.dart';
import '../../../core/models/radiologist.dart';
import '../../../core/models/user.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/locale_provider.dart';
import '../../../core/services/biometric_auth_service.dart';
import '../../../core/widgets/biometric_sign_in_tile.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../center_room/shift_coverage_card.dart' show scanTypeLabel;

const _privacyPolicyUrl = 'https://sudarad.io/privacy-policy';

/// Single profile screen for every role. Shared header (avatar, name/email,
/// role, edit-in-place basic info) plus a role-specific section: a
/// radiologist gets their overview/specializations/bio/certificate upload,
/// a registrar gets their institution/graduation/specialization fields,
/// everyone else just sees the shared parts. Replaces what used to be three
/// separate screens (generic, radiologist, registrar).
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _usersApi = UsersApi();
  final _radiologistApi = RadiologistApi();
  final _registrarApi = RegistrarApi();

  bool _editingBasicInfo = false;
  bool _savingBasicInfo = false;
  bool _uploadingAvatar = false;
  late final TextEditingController _firstNameController;
  late final TextEditingController _lastNameController;

  RadiologistProfile? _radProfile;
  int? _radSlots;
  ConfidentialityAckStatus? _confidentialityAck;
  bool _acceptingConfidentiality = false;
  bool _loadingRadExtras = false;
  String? _radExtrasError;
  final _bioController = TextEditingController();
  final _walletController = TextEditingController();
  bool _savingBio = false;
  Set<String> _modalities = {};
  bool _uploadingCert = false;
  bool _uploadingSignature = false;

  bool? _biometricSupported;
  bool _biometricEnabled = false;

  RegistrarProfile? _registrarProfile;
  bool _loadingRegistrarExtras = false;
  String? _registrarExtrasError;
  final _regPhoneController = TextEditingController();
  final _regInstitutionController = TextEditingController();
  final _regGraduationYearController = TextEditingController();
  final _regSpecializationController = TextEditingController();
  bool _savingRegistrarExtras = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authProvider).user;
    _firstNameController = TextEditingController(text: user?.firstName ?? '');
    _lastNameController = TextEditingController(text: user?.lastName ?? '');
    if (user?.role == UserRole.radiologist) _loadRadiologistExtras();
    if (user?.role == UserRole.registrar) _loadRegistrarExtras();
    _biometricEnabled = StorageService.instance.biometricLoginEnabled;
    BiometricAuthService.instance.isSupported().then((supported) {
      if (mounted) setState(() => _biometricSupported = supported);
    });
  }

  Future<void> _toggleBiometric(bool value) async {
    // Turning it ON requires proving the device can actually authenticate
    // right now — otherwise the user could lock themselves out on the very
    // next launch.
    if (value) {
      final ok = await ref.read(authProvider.notifier).verifyBiometric(
            reason: AppLocalizations.of(context)!.auth_lockSubtitle,
          );
      if (!ok) return;
    }
    await StorageService.instance.setBiometricLoginEnabled(value);
    if (mounted) setState(() => _biometricEnabled = value);
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _bioController.dispose();
    _walletController.dispose();
    _regPhoneController.dispose();
    _regInstitutionController.dispose();
    _regGraduationYearController.dispose();
    _regSpecializationController.dispose();
    super.dispose();
  }

  Future<void> _loadRadiologistExtras() async {
    setState(() {
      _loadingRadExtras = true;
      _radExtrasError = null;
    });
    try {
      final results = await Future.wait([
        _radiologistApi.myProfile(),
        _radiologistApi.slots(),
        _radiologistApi.confidentialityAckStatus(),
      ]);
      if (!mounted) return;
      final profile = results[0] as RadiologistProfile;
      setState(() {
        _radProfile = profile;
        _radSlots = results[1] as int;
        _confidentialityAck = results[2] as ConfidentialityAckStatus;
        _bioController.text = profile.bio ?? '';
        _walletController.text = profile.bravoWalletId ?? '';
        _modalities = profile.reportableModalities.toSet();
        _loadingRadExtras = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _radExtrasError = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.radProfile_loadFailed);
        _loadingRadExtras = false;
      });
    }
  }

  Future<void> _loadRegistrarExtras() async {
    setState(() {
      _loadingRegistrarExtras = true;
      _registrarExtrasError = null;
    });
    try {
      final profile = await _registrarApi.getMyProfile();
      if (!mounted) return;
      setState(() {
        _registrarProfile = profile;
        _regPhoneController.text = profile.phone ?? '';
        _regInstitutionController.text = profile.institution ?? '';
        _regGraduationYearController.text = profile.graduationYear?.toString() ?? '';
        _regSpecializationController.text = profile.specialization.join(', ');
        _loadingRegistrarExtras = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _registrarExtrasError =
            friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.registrarProfile_loadError);
        _loadingRegistrarExtras = false;
      });
    }
  }

  Future<void> _saveBasicInfo() async {
    setState(() => _savingBasicInfo = true);
    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    try {
      await _usersApi.updateMe(firstName: firstName, lastName: lastName);
      final user = ref.read(authProvider).user;
      if (user != null) {
        ref.read(authProvider.notifier).updateUser(user.copyWith(firstName: firstName, lastName: lastName));
      }
      if (mounted) {
        setState(() => _editingBasicInfo = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.profile_basicInfoUpdated)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.profile_basicInfoUpdateFailed)));
      }
    } finally {
      if (mounted) setState(() => _savingBasicInfo = false);
    }
  }

  Future<void> _pickAvatar() async {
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
    if (source == null) return;
    final photo = await ImagePicker().pickImage(source: source, imageQuality: 85, maxWidth: 800);
    if (photo == null) return;

    setState(() => _uploadingAvatar = true);
    try {
      final avatarUrl = await _usersApi.uploadAvatar(photo.path);
      final user = ref.read(authProvider).user;
      if (user != null) {
        ref.read(authProvider.notifier).updateUser(user.copyWith(avatarUrl: avatarUrl));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.profile_avatarUploadFailed)));
      }
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _saveBio() async {
    setState(() => _savingBio = true);
    try {
      final wallet = _walletController.text.trim();
      await _radiologistApi.updateMyProfile({
        'bio': _bioController.text.trim(),
        'reportableModalities': _modalities.toList()..sort(),
        if (wallet.isNotEmpty) 'bravoWalletId': wallet,
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.radProfile_profileUpdated)));
        await _loadRadiologistExtras();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.radProfile_profileUpdateFailed)));
      }
    } finally {
      if (mounted) setState(() => _savingBio = false);
    }
  }

  // The Arabic text below is the authoritative legal wording from
  // docs/DATA_RETENTION_AND_PRIVACY.md section 4.3 (backend repo). It is shown
  // as is in the Arabic UI; the English UI shows a convenience translation of
  // it (_confidentialityUndertakingTextEn) that says the Arabic prevails. Bump
  // _confidentialityTermsVersion below in lockstep with the backend's own
  // CONFIDENTIALITY_TERMS_VERSION constant whenever this wording changes —
  // an existing acceptance never carries forward across versions.
  static const _confidentialityTermsVersion = '2026-08-14';
  static const _confidentialityUndertakingText = '''
تعهد الأخصائي بالسرية وحماية بيانات المريض

يقر الطبيب الأخصائي المسجل على منصة سوداريد، وقبل اطلاعه على أي حالة طبية أو تنزيل بياناتها عبر المنصة، بما يلي:

١. يلتزم بالحفاظ التام على سرية بيانات المريض وعدم الإفصاح عنها أو مشاركتها أو نسخها أو تحويلها لأي طرف ثالث، لأي غرض خارج نطاق استخدامه المصرح به على المنصة.

٢. يقر بأن الحالات تُعرض عليه مُعرَّفة برقم تسلسلي/مرجعي خاص بالدراسة فقط، وأن اسم المريض يظهر له مُختصراً (الحرفين الأولين فقط)، وأنه لن يسعى لمعرفة هوية المريض الكاملة أو الوصول إليها بأي وسيلة خارج المنصة.

٣. يقر ويوافق على أن سوداريد مسؤولة عن حماية خصوصية بيانات المريض على مستوى المنصة (إخفاء الهوية، التحكم في الصلاحيات، تدقيق عمليات الوصول)، وأنه في حال قيامه هو بتسريب أو مشاركة بيانات أي حالة اطّلع عليها عبر المنصة مع أي طرف ثالث، تنتقل إليه المسؤولية القانونية الكاملة عن ذلك الإفصاح، ولا تتحمل سوداريد أي مسؤولية عنه، شريطة إثبات التزام المنصة بضوابط الحماية المذكورة أعلاه وقت وقوع الحادثة.

٤. يسري هذا الإقرار من تاريخ قبوله وحتى تعديل نص هذا التعهد من قبل سوداريد، عندها يُطلب من الأخصائي إعادة القبول قبل استئناف الوصول لأي حالة جديدة.
''';

  // Convenience translation for the English UI. If the Arabic wording above
  // changes, update this in the same commit and bump the terms version.
  static const _confidentialityUndertakingTextEn = '''
Specialist Confidentiality and Patient Data Protection Undertaking

The specialist physician registered on the Sudarad platform acknowledges, before viewing any medical case or downloading its data through the platform, the following:

1. They commit to keeping patient data strictly confidential and not to disclose, share, copy or transfer it to any third party, for any purpose outside their authorized use on the platform.

2. They acknowledge that cases are presented to them identified only by a serial/reference number for the study, that the patient's name appears to them abbreviated (the first two letters only), and that they will not seek to learn or access the patient's full identity by any means outside the platform.

3. They acknowledge and agree that Sudarad is responsible for protecting patient data privacy at the platform level (anonymization, access control, access auditing), and that if they themselves leak or share the data of any case they viewed through the platform with any third party, full legal responsibility for that disclosure passes to them and Sudarad bears no responsibility for it, provided that the platform's compliance with the protection controls above at the time of the incident is established.

4. This undertaking takes effect from the date of acceptance until Sudarad amends its text, at which point the specialist is required to re-accept before resuming access to any new case.

This English text is a translation provided for convenience. In case of any difference, the Arabic text prevails.
''';

  Future<void> _showConfidentialityDialog(AppLocalizations l10n) async {
    final alreadyAccepted = _confidentialityAck?.accepted == true;
    final isArabicUi = Localizations.localeOf(context).languageCode == 'ar';
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: !_acceptingConfidentiality,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(l10n.radProfile_confidentialityTitle, style: const TextStyle(color: AppColors.textPrimary)),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Directionality(
                textDirection: isArabicUi ? TextDirection.rtl : TextDirection.ltr,
                child: Text(
                  isArabicUi ? _confidentialityUndertakingText : _confidentialityUndertakingTextEn,
                  style: const TextStyle(color: AppColors.textSecondary, height: 1.6),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: _acceptingConfidentiality ? null : () => Navigator.of(dialogContext).pop(false),
              child: Text(alreadyAccepted ? l10n.common_close : l10n.common_cancel),
            ),
            if (!alreadyAccepted)
              ElevatedButton(
                onPressed: _acceptingConfidentiality
                    ? null
                    : () async {
                        setDialogState(() => _acceptingConfidentiality = true);
                        try {
                          await _radiologistApi.acceptConfidentialityAck();
                          if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
                        } catch (_) {
                          setDialogState(() => _acceptingConfidentiality = false);
                          if (dialogContext.mounted) {
                            ScaffoldMessenger.of(dialogContext)
                                .showSnackBar(SnackBar(content: Text(l10n.radProfile_confidentialityAcceptFailed)));
                          }
                        }
                      },
                child: _acceptingConfidentiality
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(l10n.radProfile_confidentialityAccept),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _acceptingConfidentiality = false);
    if (accepted == true) {
      setState(() => _confidentialityAck = ConfidentialityAckStatus(
            accepted: true,
            currentVersion: _confidentialityAck?.currentVersion ?? _confidentialityTermsVersion,
          ));
    }
  }

  Future<void> _uploadCertificate() async {
    final result = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'png']);
    if (result.isEmpty || result.single.path == null) return;
    setState(() => _uploadingCert = true);
    try {
      await _radiologistApi.uploadCertificate(result.single.path!);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.radProfile_certificateUploaded)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.radProfile_certificateUploadFailed)));
      }
    } finally {
      if (mounted) setState(() => _uploadingCert = false);
    }
  }

  Future<void> _uploadSignature() async {
    // Signature images picked directly from the gallery/camera — same
    // pattern as the avatar picker — rather than a general file browser,
    // since it's always a photo/scan of a signature, not a PDF.
    final photo = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 90);
    if (photo == null) return;
    setState(() => _uploadingSignature = true);
    try {
      await _radiologistApi.uploadSignature(photo.path);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.radProfile_signatureUploaded)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.radProfile_signatureUploadFailed)));
      }
    } finally {
      if (mounted) setState(() => _uploadingSignature = false);
    }
  }

  Future<void> _saveRegistrarExtras() async {
    setState(() => _savingRegistrarExtras = true);
    try {
      final specialization = _regSpecializationController.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      await _registrarApi.updateMyProfile(
        phone: _regPhoneController.text.trim(),
        institution: _regInstitutionController.text.trim(),
        graduationYear: int.tryParse(_regGraduationYearController.text.trim()),
        specialization: specialization,
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.registrarProfile_updateSuccess)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.registrarProfile_saveFailed)));
      }
    } finally {
      if (mounted) setState(() => _savingRegistrarExtras = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = ref.watch(authProvider).user;
    final locale = ref.watch(localeProvider);
    final isArabic = locale.languageCode == 'ar';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.profile_title),
        actions: [
          if (!_editingBasicInfo)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: l10n.profile_editButton,
              onPressed: () => setState(() => _editingBasicInfo = true),
            ),
        ],
      ),
      // Wrapped in SafeArea (matching RoleShell's own body — the shared
      // scaffold every bottom-nav screen uses) so the last item (Logout)
      // isn't drawn under a 3-button system nav bar on edge-to-edge
      // devices — this screen is a standalone pushed route, not inside
      // RoleShell, so it doesn't get that inset for free.
      body: SafeArea(child: ListView(
        padding: const EdgeInsets.all(AppTheme.spacing),
        children: [
          Center(
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 40,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.2),
                  backgroundImage: user?.avatarUrl != null ? NetworkImage(user!.avatarUrl!) : null,
                  child: user?.avatarUrl == null
                      ? Text(
                          user?.initials ?? '?',
                          style: const TextStyle(color: AppColors.primary, fontSize: 26, fontWeight: FontWeight.bold),
                        )
                      : null,
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: GestureDetector(
                    onTap: _uploadingAvatar ? null : _pickAvatar,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.background, width: 2),
                      ),
                      child: _uploadingAvatar
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.camera_alt_rounded, size: 14, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!_editingBasicInfo) ...[
            Center(
              child: Text(user?.fullName ?? '',
                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            Center(
              child: Text(user?.email ?? '', style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            ),
          ] else ...[
            TextFormField(
              controller: _firstNameController,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.profile_firstNameLabel),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _lastNameController,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.profile_lastNameLabel),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _savingBasicInfo
                      ? null
                      : () => setState(() {
                            _editingBasicInfo = false;
                            _firstNameController.text = user?.firstName ?? '';
                            _lastNameController.text = user?.lastName ?? '';
                          }),
                  child: Text(l10n.common_cancel),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _savingBasicInfo ? null : _saveBasicInfo,
                  child: _savingBasicInfo
                      ? const SizedBox(
                          width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(l10n.common_save),
                ),
              ],
            ),
          ],
          const SizedBox(height: 24),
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
                _row(l10n.profile_role, user?.role.toJson().replaceAll('_', ' ') ?? '—'),
                _row(l10n.profile_emailVerified, user?.emailVerified == true ? l10n.common_yes : l10n.common_no),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.spacing),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: SwitchListTile(
              activeThumbColor: AppColors.primary,
              secondary: const Icon(Icons.fingerprint, color: AppColors.textPrimary),
              title: Text(l10n.profile_biometricLogin, style: const TextStyle(color: AppColors.textPrimary)),
              subtitle: Text(
                _biometricSupported == false ? l10n.profile_biometricNotSupported : l10n.profile_biometricLoginSubtitle,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              value: _biometricEnabled,
              onChanged: _biometricSupported == false ? null : (value) => _toggleBiometric(value),
            ),
          ),
          const SizedBox(height: AppTheme.gap),
          const BiometricSignInTile(),
          if (user?.role == UserRole.radiologist) ...[
            const SizedBox(height: AppTheme.spacing),
            _radiologistSection(l10n),
          ],
          if (user?.role == UserRole.registrar) ...[
            const SizedBox(height: AppTheme.spacing),
            _registrarSection(l10n),
          ],
          const SizedBox(height: AppTheme.spacing),
          OutlinedButton.icon(
            onPressed: () async {
              if (user == null) return;
              await AuthApi().forgotPassword(user.email);
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(l10n.profile_passwordResetSent)));
              }
            },
            icon: const Icon(Icons.lock_reset_rounded),
            label: Text(l10n.profile_sendPasswordResetLink),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => launchUrl(Uri.parse(_privacyPolicyUrl), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.privacy_tip_outlined),
            label: Text(l10n.profile_privacyPolicy),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => context.push('/about'),
            icon: const Icon(Icons.info_outline_rounded),
            label: Text(l10n.about_title),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => ref.read(localeProvider.notifier).setLocale(Locale(isArabic ? 'en' : 'ar')),
            icon: const Icon(Icons.language_rounded),
            label: Text(isArabic ? l10n.common_languageEnglish : l10n.common_languageArabic),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final ok = await confirmAction(
                context,
                title: l10n.confirm_logoutTitle,
                message: l10n.confirm_logoutBody,
                confirmLabel: l10n.common_logout,
                destructive: true,
              );
              if (ok) ref.read(authProvider.notifier).logout();
            },
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
            icon: const Icon(Icons.logout_rounded),
            label: Text(l10n.common_logout),
          ),
        ],
      )),
    );
  }

  Widget _radiologistSection(AppLocalizations l10n) {
    if (_loadingRadExtras) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }
    if (_radExtrasError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(_radExtrasError!, style: const TextStyle(color: AppColors.danger)),
      );
    }
    final profile = _radProfile;
    if (profile == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(l10n.radProfile_overview, [
          _row(l10n.radProfile_licenseNumber, profile.licenseNumber),
          _row(l10n.radProfile_workPreference, profile.workPreference.name),
          _row(l10n.radProfile_tier, profile.tier),
          _row(l10n.radProfile_verified, profile.isVerified ? l10n.common_yes : l10n.radProfile_pending),
          _row(l10n.radProfile_availableSlots, '${_radSlots ?? '—'}'),
        ]),
        const SizedBox(height: AppTheme.gap),
        _card(l10n.radProfile_specializations, [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: profile.specialization.isEmpty
                ? [Text(l10n.radProfile_noneListed, style: const TextStyle(color: AppColors.textSecondary))]
                : profile.specialization.map((s) => Chip(label: Text(s), backgroundColor: AppColors.surfaceAlt)).toList(),
          ),
        ]),
        const SizedBox(height: AppTheme.gap),
        _card(l10n.radProfile_scanTypes, [
          Text(
            l10n.radProfile_scanTypesHint,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final type in const ['CT', 'MRI', 'XRAY', 'FLUOROSCOPY'])
                FilterChip(
                  label: Text(scanTypeLabel(l10n, type)),
                  selected: _modalities.contains(type),
                  onSelected: (on) => setState(() {
                    if (on) {
                      _modalities.add(type);
                    } else {
                      _modalities.remove(type);
                    }
                  }),
                ),
            ],
          ),
        ]),
        const SizedBox(height: AppTheme.gap),
        _card(l10n.radProfile_bio, [
          TextField(
            controller: _bioController,
            maxLines: 4,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: InputDecoration(hintText: l10n.radProfile_bioHint),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _walletController,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            style: const TextStyle(color: AppColors.textPrimary),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: l10n.wallet_numberLabel,
              helperText: l10n.wallet_radiologistHelper,
              helperMaxLines: 3,
            ),
          ),
          WalletVerificationStatus(
            typed: _walletController.text,
            saved: profile.bravoWalletId,
            verified: profile.bravoWalletVerified,
            onVerified: _loadRadiologistExtras,
          ),
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: ElevatedButton(
              onPressed: _savingBio ? null : _saveBio,
              child: _savingBio
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(l10n.common_save),
            ),
          ),
        ]),
        const SizedBox(height: AppTheme.gap),
        OutlinedButton.icon(
          onPressed: _uploadingCert ? null : _uploadCertificate,
          icon: _uploadingCert
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.upload_file_rounded),
          label: Text(l10n.radProfile_uploadCertificate),
        ),
        const SizedBox(height: AppTheme.gap),
        OutlinedButton.icon(
          onPressed: _uploadingSignature ? null : _uploadSignature,
          icon: _uploadingSignature
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.draw_outlined),
          label: Text(l10n.radProfile_uploadSignature),
        ),
        if (profile.contractedCenterId != null) ...[
          const SizedBox(height: AppTheme.gap),
          OutlinedButton.icon(
            onPressed: () => context.push('/radiologist/room', extra: {
              'centerId': profile.contractedCenterId!,
              'centerName': profile.contractedCenterName ?? '',
            }),
            icon: const Icon(Icons.meeting_room_outlined),
            label: Text(l10n.radProfile_myRoom),
          ),
        ],
        const SizedBox(height: AppTheme.gap),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Icon(
                _confidentialityAck?.accepted == true ? Icons.verified_user_rounded : Icons.gpp_maybe_outlined,
                color: _confidentialityAck?.accepted == true ? AppColors.success : AppColors.amber,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.radProfile_confidentialityTitle,
                        style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                    Text(
                      _confidentialityAck?.accepted == true
                          ? l10n.radProfile_confidentialityAccepted
                          : l10n.radProfile_confidentialityNotAccepted,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => _showConfidentialityDialog(l10n),
                child: Text(
                  _confidentialityAck?.accepted == true ? l10n.common_view : l10n.radProfile_confidentialityAccept,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _registrarSection(AppLocalizations l10n) {
    if (_loadingRegistrarExtras) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }
    if (_registrarExtrasError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(_registrarExtrasError!, style: const TextStyle(color: AppColors.danger)),
      );
    }
    if (_registrarProfile == null) return const SizedBox.shrink();
    return _card(l10n.registrarProfile_title, [
      TextField(
        controller: _regPhoneController,
        keyboardType: TextInputType.phone,
        // Force LTR: a phone number like "+2499..." gets its leading "+"
        // bidi-reordered to the wrong end when the ambient locale is Arabic.
        textDirection: TextDirection.ltr,
        style: const TextStyle(color: AppColors.textPrimary),
        decoration: InputDecoration(labelText: l10n.registrarProfile_phoneLabel),
      ),
      const SizedBox(height: AppTheme.gap),
      TextField(
        controller: _regInstitutionController,
        style: const TextStyle(color: AppColors.textPrimary),
        decoration: InputDecoration(labelText: l10n.registrarProfile_institutionLabel),
      ),
      const SizedBox(height: AppTheme.gap),
      TextField(
        controller: _regGraduationYearController,
        keyboardType: TextInputType.number,
        style: const TextStyle(color: AppColors.textPrimary),
        decoration: InputDecoration(labelText: l10n.registrarProfile_graduationYearLabel),
      ),
      const SizedBox(height: AppTheme.gap),
      TextField(
        controller: _regSpecializationController,
        style: const TextStyle(color: AppColors.textPrimary),
        decoration: InputDecoration(
          labelText: l10n.registrarProfile_specializationsLabel,
          hintText: l10n.registrarProfile_specializationsHint,
        ),
      ),
      const SizedBox(height: AppTheme.spacing),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: ElevatedButton(
          onPressed: _savingRegistrarExtras ? null : _saveRegistrarExtras,
          child: Text(_savingRegistrarExtras ? l10n.registrarProfile_saving : l10n.common_save),
        ),
      ),
    ]);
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
