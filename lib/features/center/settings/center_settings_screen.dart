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
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';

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
          fallback: 'Failed to load center profile',
        );
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final technicianMode = ref.watch(authProvider).technicianMode;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Settings'),
        bottom: _loading || _error != null
            ? null
            : TabBar(
                controller: _tabController,
                isScrollable: true,
                tabs: const [
                  Tab(text: 'General'),
                  Tab(text: 'Services'),
                  Tab(text: 'Notifications'),
                  Tab(text: 'Preferences'),
                  Tab(text: 'Agent'),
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
                        _sectionCard('Account', [
                          _row('Signed in as', user?.fullName ?? '—'),
                          _row('Email', user?.email ?? '—'),
                          _row(
                            'Verified',
                            _center?.isVerified == true
                                ? 'Yes'
                                : 'Pending verification',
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
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Technician mode',
                                      style: TextStyle(
                                        color: AppColors.textPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      'Switch to the scanner-side workflow on this device',
                                      style: TextStyle(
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
                      ],
                    ),
                  ),
                  SizedBox(
                    // Bounded (not flex) height so TabBarView works inside
                    // the outer SingleChildScrollView — each tab already
                    // scrolls its own content within this box.
                    height: MediaQuery.sizeOf(context).height * 0.65,
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _GeneralTab(
                          center: _center!,
                          api: _api,
                          onSaved: (c) => setState(() => _center = c),
                        ),
                        _ServicesTab(
                          center: _center!,
                          api: _api,
                          onSaved: (c) => setState(() => _center = c),
                        ),
                        const _NotificationsTab(),
                        const _PreferencesTab(),
                        const _AgentTab(),
                      ],
                    ),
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
                      label: const Text('Logout'),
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
  bool _saving = false;
  String? _error;
  bool _saved = false;

  @override
  void dispose() {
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
        city: _cityController.text.trim().isEmpty
            ? null
            : _cityController.text.trim(),
        website: _websiteController.text.trim().isEmpty
            ? null
            : _websiteController.text.trim(),
        accountNumber: _accountNumberController.text.trim().isEmpty
            ? null
            : _accountNumberController.text.trim(),
      );
      widget.onSaved(updated);
      if (mounted) setState(() => _saved = true);
    } catch (_) {
      setState(() => _error = 'Failed to save changes.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(labelText: 'Center name'),
          ),
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _addressController,
            decoration: const InputDecoration(labelText: 'Address'),
          ),
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _phoneController,
            decoration: const InputDecoration(labelText: 'Phone'),
          ),
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _cityController,
            decoration: const InputDecoration(labelText: 'City'),
          ),
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _websiteController,
            decoration: const InputDecoration(labelText: 'Website'),
          ),
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _accountNumberController,
            decoration: const InputDecoration(labelText: 'Account number'),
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
            const Text(
              'Saved.',
              style: TextStyle(color: AppColors.success, fontSize: 12),
            ),
          ],
          const SizedBox(height: AppTheme.spacing),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving...' : 'Save'),
            ),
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
      setState(() => _error = 'Failed to save changes.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Select the scan types this center offers',
            style: TextStyle(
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
            const Text(
              'Saved.',
              style: TextStyle(color: AppColors.success, fontSize: 12),
            ),
          ],
          const SizedBox(height: AppTheme.spacing),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving...' : 'Save'),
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
    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        SwitchListTile(
          title: const Text('New studies'),
          subtitle: const Text(
            'Notify when a new study is assigned to this center',
          ),
          value: _storage.notifyNewStudies,
          onChanged: (v) => setState(() => _storage.setNotifyNewStudies(v)),
        ),
        SwitchListTile(
          title: const Text('Report ready'),
          subtitle: const Text('Notify when a radiologist completes a report'),
          value: _storage.notifyReportReady,
          onChanged: (v) => setState(() => _storage.setNotifyReportReady(v)),
        ),
        SwitchListTile(
          title: const Text('Pricing updates'),
          subtitle: const Text('Notify on pricing approval changes'),
          value: _storage.notifyPricingUpdates,
          onChanged: (v) => setState(() => _storage.setNotifyPricingUpdates(v)),
        ),
        SwitchListTile(
          title: const Text('Email summary'),
          subtitle: const Text('Receive a periodic email summary'),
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
    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        const Text(
          'Theme',
          style: TextStyle(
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
        const Text(
          'Timezone',
          style: TextStyle(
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
        const Text(
          'Date format',
          style: TextStyle(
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
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    StorageService.instance.getAccessToken().then((t) {
      if (mounted) setState(() => _token = t);
    });
  }

  @override
  Widget build(BuildContext context) {
    final masked = _token == null
        ? '—'
        : _revealed
        ? _token!
        : '•' * 24;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Access token',
            style: TextStyle(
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
                      label: Text(_revealed ? 'Hide' : 'Reveal'),
                    ),
                    TextButton.icon(
                      onPressed: _token == null
                          ? null
                          : () {
                              Clipboard.setData(ClipboardData(text: _token!));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Token copied to clipboard'),
                                ),
                              );
                            },
                      icon: const Icon(Icons.copy_outlined),
                      label: const Text('Copy'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.spacing),
          const Text(
            'Scanner agent setup',
            style: TextStyle(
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
            child: const Text(
              'Use this access token as SUDARAD_TOKEN in the scanner agent\'s .env file, '
              'along with the center\'s scanner IP, to authorize the local DICOM upload agent.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
