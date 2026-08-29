import 'package:flutter/material.dart';
import '../../../core/api/registrar_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Registrar's own profile: institution, graduation year, and specialization.
class RegistrarProfileScreen extends StatefulWidget {
  const RegistrarProfileScreen({super.key});

  @override
  State<RegistrarProfileScreen> createState() => _RegistrarProfileScreenState();
}

class _RegistrarProfileScreenState extends State<RegistrarProfileScreen> {
  final _api = RegistrarApi();
  final _phoneController = TextEditingController();
  final _institutionController = TextEditingController();
  final _graduationYearController = TextEditingController();
  final _specializationController = TextEditingController();

  bool _loading = true;
  String? _error;
  bool _saving = false;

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
      final profile = await _api.getMyProfile();
      setState(() {
        _phoneController.text = profile.phone ?? '';
        _institutionController.text = profile.institution ?? '';
        _graduationYearController.text = profile.graduationYear?.toString() ?? '';
        _specializationController.text = profile.specialization.join(', ');
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(
            e, fallback: AppLocalizations.of(context)!.registrarProfile_loadError);
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final specialization = _specializationController.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      await _api.updateMyProfile(
        phone: _phoneController.text.trim(),
        institution: _institutionController.text.trim(),
        graduationYear: int.tryParse(_graduationYearController.text.trim()),
        specialization: specialization,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.registrarProfile_updateSuccess)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.registrarProfile_saveFailed)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _institutionController.dispose();
    _graduationYearController.dispose();
    _specializationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.registrarProfile_title)),
      body: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(AppTheme.spacing),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        // Force LTR: a phone number like "+2499..." gets its
                        // leading "+" bidi-reordered to the wrong end when
                        // the ambient locale is Arabic otherwise.
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(labelText: l10n.registrarProfile_phoneLabel),
                      ),
                      const SizedBox(height: AppTheme.gap),
                      TextField(
                        controller: _institutionController,
                        decoration: InputDecoration(labelText: l10n.registrarProfile_institutionLabel),
                      ),
                      const SizedBox(height: AppTheme.gap),
                      TextField(
                        controller: _graduationYearController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: l10n.registrarProfile_graduationYearLabel),
                      ),
                      const SizedBox(height: AppTheme.gap),
                      TextField(
                        controller: _specializationController,
                        decoration: InputDecoration(
                          labelText: l10n.registrarProfile_specializationsLabel,
                          hintText: l10n.registrarProfile_specializationsHint,
                        ),
                      ),
                      const SizedBox(height: AppTheme.spacing),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _saving ? null : _save,
                          child: Text(_saving ? l10n.registrarProfile_saving : l10n.common_save),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
