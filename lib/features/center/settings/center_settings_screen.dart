import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/centers_api.dart';
import '../../../core/constants/modality_subtypes.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/biometric_sign_in_tile.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/wallet_verification_status.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/location_picker.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Center-admin: general center profile fields, available scan types,
/// notification/display preferences, and logout.
class CenterSettingsScreen extends ConsumerStatefulWidget {
  const CenterSettingsScreen({super.key});

  @override
  ConsumerState<CenterSettingsScreen> createState() =>
      _CenterSettingsScreenState();
}

class _CenterSettingsScreenState extends ConsumerState<CenterSettingsScreen>
    with SingleTickerProviderStateMixin {
  final _api = CentersApi();
  MedicalCenter? _center;
  bool _loading = true;
  String? _error;
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final center = await _api.myCenter();
      setState(() {
        _center = center;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(
          e,
          fallback: AppLocalizations.of(context)!.centerSettings_loadError,
        );
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = ref.watch(authProvider).user;
    final technicianMode = ref.watch(authProvider).technicianMode;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.centerSettings_title),
        bottom: _loading || _error != null
            ? null
            : TabBar(
                controller: _tabController,
                isScrollable: true,
                tabs: [
                  Tab(text: l10n.centerSettings_generalTab),
                  Tab(text: l10n.centerSettings_servicesTab),
                  Tab(text: l10n.centerSettings_notificationsTab),
                  Tab(text: l10n.centerSettings_preferencesTab),
                  Tab(text: l10n.centerSettings_agentTab),
                ],
              ),
      ),
      body: _loading
          ? const LoadingShimmerList(itemCount: 3)
          : _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          // A plain Column here (fixed-height header + Expanded
          // TabBarView + fixed-height footer) overflowed in landscape,
          // where the shorter viewport leaves no room for the Expanded
          // section once the header/footer take their fixed space —
          // each tab already scrolls its own content, so the fix is to
          // let the whole page scroll too, giving TabBarView a bounded
          // (not flex) height instead of relying on Expanded.
          : SingleChildScrollView(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(AppTheme.spacing),
                    child: Column(
                      children: [
                        _sectionCard(l10n.centerSettings_accountSectionTitle, [
                          _row(l10n.centerSettings_signedInAsLabel, user?.fullName ?? '—'),
                          _row(l10n.common_email, user?.email ?? '—'),
                          _row(
                            l10n.centerSettings_verifiedLabel,
                            _center?.isVerified == true
                                ? l10n.common_yes
                                : l10n.centerSettings_pendingVerificationLabel,
                          ),
                        ]),
                        const SizedBox(height: AppTheme.gap),
                        Container(
                          padding: const EdgeInsets.all(AppTheme.spacing),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(
                              AppTheme.cardRadius,
                            ),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.centerSettings_technicianModeTitle,
                                      style: const TextStyle(
                                        color: AppColors.textPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      l10n.centerSettings_technicianModeSubtitle,
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: technicianMode,
                                onChanged: (value) async {
                                  await ref
                                      .read(authProvider.notifier)
                                      .setTechnicianMode(value);
                                  if (context.mounted) {
                                    context.go(
                                      value
                                          ? '/technician/dashboard'
                                          : '/center/dashboard',
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppTheme.gap),
                        const BiometricSignInTile(),
                      ],
                    ),
                  ),
                  // The selected tab renders inline (no nested scroll view of its
                  // own), so the whole page — header cards, tab content and the
                  // logout button — moves with a single drag.
                  ListenableBuilder(
                    listenable: _tabController,
                    builder: (context, _) => switch (_tabController.index) {
                      0 => _GeneralTab(
                        center: _center!,
                        api: _api,
                        onSaved: (c) => setState(() => _center = c),
                      ),
                      1 => _ServicesTab(
                        center: _center!,
                        api: _api,
                        onSaved: (c) => setState(() => _center = c),
                      ),
                      2 => const _NotificationsTab(),
                      3 => const _PreferencesTab(),
                      _ => const _AgentTab(),
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.all(AppTheme.spacing),
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await ref.read(authProvider.notifier).logout();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger,
                      ),
                      icon: const Icon(Icons.logout_rounded),
                      label: Text(l10n.common_logout),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _sectionCard(String title, List<Widget> children) {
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
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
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
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GeneralTab extends StatefulWidget {
  final MedicalCenter center;
  final CentersApi api;
  final ValueChanged<MedicalCenter> onSaved;

  const _GeneralTab({
    required this.center,
    required this.api,
    required this.onSaved,
  });

  @override
  State<_GeneralTab> createState() => _GeneralTabState();
}

class _GeneralTabState extends State<_GeneralTab> {
  late final _nameController = TextEditingController(text: widget.center.name);
  late final _addressController = TextEditingController(
    text: widget.center.address ?? '',
  );
  late final _phoneController = TextEditingController(
    text: widget.center.phone ?? '',
  );
  late final _cityController = TextEditingController(
    text: widget.center.city ?? '',
  );
  late final _websiteController = TextEditingController(
    text: widget.center.website ?? '',
  );
  late final _accountNumberController = TextEditingController(
    text: widget.center.accountNumber ?? '',
  );
  late final _walletController = TextEditingController(
    text: widget.center.walletAccountId ?? '',
  );
  late double? _latitude = widget.center.latitude;
  late double? _longitude = widget.center.longitude;
  bool _saving = false;
  String? _error;
  bool _saved = false;

  @override
  void dispose() {
    _walletController.dispose();
    _nameController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _cityController.dispose();
    _websiteController.dispose();
    _accountNumberController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
      _saved = false;
    });
    try {
      final updated = await widget.api.updateGeneral(
        widget.center.id,
        name: _nameController.text.trim(),
        address: _addressController.text.trim(),
        phone: _phoneController.text.trim(),
        latitude: _latitude,
        longitude: _longitude,
        city: _cityController.text.trim().isEmpty
            ? null
            : _cityController.text.trim(),
        website: _websiteController.text.trim().isEmpty
            ? null
            : _websiteController.text.trim(),
        accountNumber: _accountNumberController.text.trim().isEmpty
            ? null
            : _accountNumberController.text.trim(),
        walletAccountId: _walletController.text.trim().isEmpty
            ? null
            : _walletController.text.trim(),
      );
      widget.onSaved(updated);
      if (mounted) setState(() => _saved = true);
    } catch (_) {
      setState(() => _error = AppLocalizations.of(context)!.common_failedToSaveChanges);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.all(AppTheme.spacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _nameController,
            decoration: InputDecoration(labelText: l10n.centerSettings_centerNameLabel),
          ),
          const SizedBox(height: AppTheme.gap),
          LocationPicker(
            addressController: _addressController,
            latitude: _latitude,
            longitude: _longitude,
            onChanged: (lat, lng, city) => setState(() {
              _latitude = lat;
              _longitude = lng;
              if (city != null && city.isNotEmpty) _cityController.text = city;
            }),
          ),
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            // Force LTR: a phone number like "+2499..." gets its leading
            // "+" bidi-reordered to the wrong end when the ambient locale
            // is Arabic otherwise.
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: l10n.centerSettings_phoneLabel),
          ),
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _cityController,
            decoration: InputDecoration(labelText: l10n.centerSettings_cityLabel),
          ),
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _websiteController,
            decoration: InputDecoration(labelText: l10n.centerSettings_websiteLabel),
          ),
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _accountNumberController,
            decoration: InputDecoration(labelText: l10n.centerSettings_accountNumberLabel),
          ),
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _walletController,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: l10n.wallet_numberLabel,
              helperText: l10n.wallet_numberHelper,
              helperMaxLines: 3,
            ),
          ),
          WalletVerificationStatus(
            typed: _walletController.text,
            saved: widget.center.walletAccountId,
            verified: widget.center.walletVerified,
            onVerified: () async {
              final updated = await widget.api.myCenter();
              widget.onSaved(updated);
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(color: AppColors.danger, fontSize: 12),
            ),
          ],
          if (_saved) ...[
            const SizedBox(height: 8),
            Text(
              l10n.common_saved,
              style: const TextStyle(color: AppColors.success, fontSize: 12),
            ),
          ],
          const SizedBox(height: AppTheme.spacing),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? l10n.common_saving : l10n.common_save),
            ),
          ),
          const SizedBox(height: AppTheme.spacing),
          _ReportTemplateCard(api: widget.api),
        ],
      ),
    );
  }
}

/// Upload/replace/remove the center's report template (letterhead image, PDF
/// or DOCX) that is drawn at the top of its patients' report PDFs.
class _ReportTemplateCard extends StatefulWidget {
  final CentersApi api;

  const _ReportTemplateCard({required this.api});

  @override
  State<_ReportTemplateCard> createState() => _ReportTemplateCardState();
}

class _ReportTemplateCardState extends State<_ReportTemplateCard> {
  CenterReportTemplate? _template;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final template = await widget.api.myReportTemplate();
      if (mounted) setState(() => _template = template);
    } catch (e) {
      if (mounted) {
        setState(() => _error = friendlyErrorMessage(
              e,
              fallback: AppLocalizations.of(context)!.centerSettings_reportTemplateLoadFailed,
            ));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _upload() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'pdf', 'docx'],
    );
    if (result.isEmpty || result.single.path == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final template = await widget.api.uploadReportTemplate(result.single.path!);
      if (mounted) setState(() => _template = template);
    } catch (e) {
      if (mounted) {
        setState(() => _error = extractApiErrorMessage(
              e,
              fallback: AppLocalizations.of(context)!.centerSettings_reportTemplateUploadFailed,
            ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.deleteReportTemplate();
      if (mounted) setState(() => _template = CenterReportTemplate(hasTemplate: false));
    } catch (e) {
      if (mounted) {
        setState(() => _error = extractApiErrorMessage(
              e,
              fallback: AppLocalizations.of(context)!.centerSettings_reportTemplateRemoveFailed,
            ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final has = _template?.hasTemplate ?? false;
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
          Text(
            l10n.centerSettings_reportTemplateTitle,
            style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.centerSettings_reportTemplateDescription,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: CircularProgressIndicator(strokeWidth: 2))
          else if (has)
            Row(
              children: [
                const Icon(Icons.description_outlined, color: AppColors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _template?.fileName ?? '',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textPrimary),
                  ),
                ),
                IconButton(
                  onPressed: _busy ? null : _remove,
                  icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                  tooltip: l10n.centerSettings_reportTemplateRemove,
                ),
              ],
            )
          else
            Text(
              l10n.centerSettings_reportTemplateNone,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: (_loading || _busy) ? null : _upload,
            icon: _busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.upload_file_outlined, size: 18),
            label: Text(has ? l10n.centerSettings_reportTemplateReplace : l10n.centerSettings_reportTemplateUpload),
          ),
        ],
      ),
    );
  }
}

class _ServicesTab extends StatefulWidget {
  final MedicalCenter center;
  final CentersApi api;
  final ValueChanged<MedicalCenter> onSaved;

  const _ServicesTab({
    required this.center,
    required this.api,
    required this.onSaved,
  });

  @override
  State<_ServicesTab> createState() => _ServicesTabState();
}

class _ServicesTabState extends State<_ServicesTab> {
  final Set<String> _selected = <String>{};
  bool _saving = false;
  String? _error;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _selected.addAll(widget.center.availableScans);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
      _saved = false;
    });
    try {
      final updated = await widget.api.updateScans(_selected.toList());
      widget.onSaved(updated);
      if (mounted) setState(() => _saved = true);
    } catch (_) {
      setState(() => _error = AppLocalizations.of(context)!.common_failedToSaveChanges);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.all(AppTheme.spacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.centerSettings_selectScanTypesLabel,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppTheme.gap),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final scan in allScanTypes)
                FilterChip(
                  label: Text(scan),
                  selected: _selected.contains(scan),
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _selected.add(scan);
                      } else {
                        _selected.remove(scan);
                      }
                    });
                  },
                ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(color: AppColors.danger, fontSize: 12),
            ),
          ],
          if (_saved) ...[
            const SizedBox(height: 8),
            Text(
              l10n.common_saved,
              style: const TextStyle(color: AppColors.success, fontSize: 12),
            ),
          ],
          const SizedBox(height: AppTheme.spacing),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? l10n.common_saving : l10n.common_save),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationsTab extends StatefulWidget {
  const _NotificationsTab();

  @override
  State<_NotificationsTab> createState() => _NotificationsTabState();
}

class _NotificationsTabState extends State<_NotificationsTab> {
  final _storage = StorageService.instance;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        SwitchListTile(
          title: Text(l10n.centerSettings_notifyNewStudiesTitle),
          subtitle: Text(l10n.centerSettings_notifyNewStudiesSubtitle),
          value: _storage.notifyNewStudies,
          onChanged: (v) => setState(() => _storage.setNotifyNewStudies(v)),
        ),
        SwitchListTile(
          title: Text(l10n.centerSettings_notifyReportReadyTitle),
          subtitle: Text(l10n.centerSettings_notifyReportReadySubtitle),
          value: _storage.notifyReportReady,
          onChanged: (v) => setState(() => _storage.setNotifyReportReady(v)),
        ),
        SwitchListTile(
          title: Text(l10n.centerSettings_notifyPricingUpdatesTitle),
          subtitle: Text(l10n.centerSettings_notifyPricingUpdatesSubtitle),
          value: _storage.notifyPricingUpdates,
          onChanged: (v) => setState(() => _storage.setNotifyPricingUpdates(v)),
        ),
        SwitchListTile(
          title: Text(l10n.centerSettings_notifyEmailSummaryTitle),
          subtitle: Text(l10n.centerSettings_notifyEmailSummarySubtitle),
          value: _storage.notifyEmailSummary,
          onChanged: (v) => setState(() => _storage.setNotifyEmailSummary(v)),
        ),
      ],
    );
  }
}

class _PreferencesTab extends StatefulWidget {
  const _PreferencesTab();

  @override
  State<_PreferencesTab> createState() => _PreferencesTabState();
}

class _PreferencesTabState extends State<_PreferencesTab> {
  final _storage = StorageService.instance;

  static const _themes = ['system', 'light', 'dark'];
  static const _timezones = ['Africa/Khartoum', 'UTC', 'Africa/Cairo'];
  static const _dateFormats = ['DD/MM/YYYY', 'MM/DD/YYYY', 'YYYY-MM-DD'];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        Text(
          l10n.centerSettings_themeLabel,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: _storage.prefTheme,
          items: _themes
              .map((t) => DropdownMenuItem(value: t, child: Text(t)))
              .toList(),
          onChanged: (v) => setState(() => _storage.setPrefTheme(v!)),
        ),
        const SizedBox(height: AppTheme.spacing),
        Text(
          l10n.centerSettings_timezoneLabel,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: _storage.prefTimezone,
          items: _timezones
              .map((t) => DropdownMenuItem(value: t, child: Text(t)))
              .toList(),
          onChanged: (v) => setState(() => _storage.setPrefTimezone(v!)),
        ),
        const SizedBox(height: AppTheme.spacing),
        Text(
          l10n.centerSettings_dateFormatLabel,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: _storage.prefDateFormat,
          items: _dateFormats
              .map((t) => DropdownMenuItem(value: t, child: Text(t)))
              .toList(),
          onChanged: (v) => setState(() => _storage.setPrefDateFormat(v!)),
        ),
      ],
    );
  }
}

class _AgentTab extends StatefulWidget {
  const _AgentTab();

  @override
  State<_AgentTab> createState() => _AgentTabState();
}

class _AgentTabState extends State<_AgentTab> {
  String? _token;
  String? _refreshToken;
  bool _revealed = false;
  bool _refreshRevealed = false;

  @override
  void initState() {
    super.initState();
    StorageService.instance.getAccessToken().then((t) {
      if (mounted) setState(() => _token = t);
    });
    StorageService.instance.getRefreshToken().then((t) {
      if (mounted) setState(() => _refreshToken = t);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final masked = _token == null
        ? '—'
        : _revealed
        ? _token!
        : '•' * 24;
    final refreshMasked = _refreshToken == null
        ? '—'
        : _refreshRevealed
        ? _refreshToken!
        : '•' * 24;
    return Padding(
      padding: const EdgeInsets.all(AppTheme.spacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.centerSettings_accessTokenLabel,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppTheme.spacing),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius - 4),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  masked,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: AppTheme.gap),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => setState(() => _revealed = !_revealed),
                      icon: Icon(
                        _revealed
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      label: Text(_revealed ? l10n.centerSettings_hideButton : l10n.centerSettings_revealButton),
                    ),
                    TextButton.icon(
                      onPressed: _token == null
                          ? null
                          : () {
                              Clipboard.setData(ClipboardData(text: _token!));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(l10n.centerSettings_tokenCopiedMessage),
                                ),
                              );
                            },
                      icon: const Icon(Icons.copy_outlined),
                      label: Text(l10n.common_copy),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.spacing),
          Text(
            l10n.centerSettings_refreshTokenLabel,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppTheme.spacing),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius - 4),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  refreshMasked,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: AppTheme.gap),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => setState(() => _refreshRevealed = !_refreshRevealed),
                      icon: Icon(
                        _refreshRevealed
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      label: Text(_refreshRevealed ? l10n.centerSettings_hideButton : l10n.centerSettings_revealButton),
                    ),
                    TextButton.icon(
                      onPressed: _refreshToken == null
                          ? null
                          : () {
                              Clipboard.setData(ClipboardData(text: _refreshToken!));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(l10n.centerSettings_tokenCopiedMessage),
                                ),
                              );
                            },
                      icon: const Icon(Icons.copy_outlined),
                      label: Text(l10n.common_copy),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.spacing),
          Text(
            l10n.centerSettings_scannerAgentSetupLabel,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppTheme.spacing),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius - 4),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              l10n.centerSettings_scannerAgentSetupHint,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
