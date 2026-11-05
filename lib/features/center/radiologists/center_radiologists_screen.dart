import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/centers_api.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Center-admin: manage the center's contracted radiologists and search
/// for/contract new ones, across two tabs.
class CenterRadiologistsScreen extends StatefulWidget {
  const CenterRadiologistsScreen({super.key});

  @override
  State<CenterRadiologistsScreen> createState() =>
      _CenterRadiologistsScreenState();
}

class _CenterRadiologistsScreenState extends State<CenterRadiologistsScreen>
    with SingleTickerProviderStateMixin {
  final _radiologistApi = RadiologistApi();
  final _centersApi = CentersApi();
  late final TabController _tabController;

  MedicalCenter? _center;
  List<ContractedRadiologist>? _contracted;
  List<RadiologistSearchResult>? _available;
  bool _loading = true;
  String? _error;

  final _searchController = TextEditingController();
  String? _specializationFilter;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final center = await _centersApi.myCenter();
      List<ContractedRadiologist> contracted = [];
      List<RadiologistSearchResult> available = [];
      if (center.isVerified) {
        final results = await Future.wait([
          _centersApi.getContracts(center.id),
          _radiologistApi.search(isVerified: true, workPreference: 'PER_CASE'),
        ]);
        contracted = results[0] as List<ContractedRadiologist>;
        available = results[1] as List<RadiologistSearchResult>;
      }
      if (!mounted) return;
      setState(() {
        _center = center;
        _contracted = contracted;
        _available = available;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(
          e,
          fallback: AppLocalizations.of(context)!.centerRadiologists_loadError,
        );
        _loading = false;
      });
    }
  }

  List<String> get _specializations {
    final set = <String>{};
    for (final r in _contracted ?? []) {
      set.addAll(r.specialization);
    }
    for (final r in _available ?? []) {
      set.addAll(r.specialization);
    }
    return set.toList()..sort();
  }

  bool _matchesSearch(String name, String email) {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) || email.toLowerCase().contains(q);
  }

  List<ContractedRadiologist> get _filteredContracted {
    return (_contracted ?? []).where((r) {
      if (!_matchesSearch(r.fullName, r.email)) return false;
      if (_specializationFilter != null &&
          !r.specialization.contains(_specializationFilter)) {
        return false;
      }
      return true;
    }).toList();
  }

  List<RadiologistSearchResult> get _filteredAvailable {
    final unavailableIds = (_contracted ?? [])
        .where((contract) => contract.blocksNewContract)
        .map((contract) => contract.radiologistId)
        .toSet();
    return (_available ?? []).where((r) {
      if (unavailableIds.contains(r.id)) return false;
      if (!_matchesSearch(r.fullName, r.email)) return false;
      if (_specializationFilter != null &&
          !r.specialization.contains(_specializationFilter)) {
        return false;
      }
      return true;
    }).toList();
  }

  Future<void> _contract(RadiologistSearchResult r) async {
    final l10n = AppLocalizations.of(context)!;
    final doctorName = l10n.common_doctorNameLabel(r.fullName);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.centerRadiologists_contractDialogTitle),
        content: Text(
          l10n.centerRadiologists_contractDialogMessage(doctorName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.common_cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.centerRadiologists_contractButton),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _centersApi.createContract(_center!.id, r.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.centerRadiologists_invitationSent(doctorName)),
          ),
        );
      }
      _load();
    } on Object catch (e) {
      final message = e.toString().contains('already')
          ? l10n.centerRadiologists_alreadyContractedError
          : l10n.centerRadiologists_createContractError;
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }

  Future<void> _terminate(ContractedRadiologist r) async {
    final l10n = AppLocalizations.of(context)!;
    final doctorName = l10n.common_doctorNameLabel(r.fullName);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.centerRadiologists_terminateDialogTitle),
        content: Text(
          l10n.centerRadiologists_terminateDialogMessage(doctorName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.common_cancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.centerRadiologists_terminateButton),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _centersApi.terminateContract(r.contractId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.centerRadiologists_contractTerminatedSuccess),
          ),
        );
      }
      _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.centerRadiologists_terminateError)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.centerRadiologists_title),
        actions: [
          if (!_loading && _error == null && _center?.isVerified == true) ...[
            IconButton(
              tooltip: l10n.centerRoom_title(_center!.name),
              onPressed: () => context.push(
                '/center/room',
                extra: {'centerId': _center!.id, 'centerName': _center!.name},
              ),
              icon: const Icon(Icons.meeting_room_outlined),
            ),
            IconButton(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ],
        bottom: _loading || _error != null || _center?.isVerified != true
            ? null
            : TabBar(
                controller: _tabController,
                tabs: [
                  Tab(
                    text: l10n.centerRadiologists_contractedTab(
                      _contracted?.length ?? 0,
                    ),
                  ),
                  Tab(
                    text: l10n.centerRadiologists_availableTab(
                      _available?.length ?? 0,
                    ),
                  ),
                ],
              ),
      ),
      body: _loading
          ? const LoadingShimmerList()
          : _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : _buildBody(),
    );
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    final center = _center!;
    if (!center.isVerified) {
      return EmptyView(
        icon: Icons.verified_outlined,
        title: l10n.common_verificationRequired,
        subtitle: l10n.centerRadiologists_verificationRequiredMessage,
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppTheme.spacing),
          child: Column(
            children: [
              TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: l10n.centerRadiologists_searchHint,
                  prefixIcon: const Icon(Icons.search_rounded),
                ),
              ),
              if (_specializations.isNotEmpty) ...[
                const SizedBox(height: AppTheme.gap),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _specChip(
                        l10n.common_all,
                        _specializationFilter == null,
                        () => setState(() => _specializationFilter = null),
                      ),
                      for (final spec in _specializations)
                        _specChip(
                          spec,
                          _specializationFilter == spec,
                          () => setState(() => _specializationFilter = spec),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [_buildContractedTab(), _buildAvailableTab()],
          ),
        ),
      ],
    );
  }

  Widget _specChip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: AppColors.primary.withValues(alpha: 0.25),
        labelStyle: TextStyle(
          color: selected ? AppColors.primary : AppColors.textSecondary,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildContractedTab() {
    final l10n = AppLocalizations.of(context)!;
    final list = _filteredContracted;
    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => withCacheBypass(_load),
        child: ListView(
          children: [
            const SizedBox(height: 80),
            EmptyView(
              icon: Icons.people_outline_rounded,
              title: l10n.centerRadiologists_noContractedYet,
            ),
          ],
        ),
      );
    }
    final dateFormat = KhartoumDateFormat('MMM yyyy');
    return RefreshIndicator(
      onRefresh: () => withCacheBypass(_load),
      child: ListView.separated(
        padding: const EdgeInsets.all(AppTheme.spacing),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
        itemBuilder: (context, index) {
          final r = list[index];
          return Container(
            padding: const EdgeInsets.all(AppTheme.spacing),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _avatar(r.firstName),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.common_doctorNameLabel(r.fullName),
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            r.email,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _ratingBadge(r.rating, r.totalReviews),
                  ],
                ),
                const SizedBox(height: 10),
                if (r.specialization.isNotEmpty)
                  Text(
                    r.specialization.join(', '),
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                const SizedBox(height: 6),
                Text(
                  l10n.centerRadiologists_contractPeriod(
                    dateFormat.format(r.startDate),
                    dateFormat.format(r.endDate),
                  ),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
                if (!r.isActive) ...[
                  const SizedBox(height: 8),
                  Text(
                    r.status == 'PENDING'
                        ? l10n.centerRadiologists_pendingAcceptance
                        : l10n.centerRadiologists_inactive,
                    style: const TextStyle(
                      color: AppColors.amber,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                if (r.isActive)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: () => _terminate(r),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                      ),
                      icon: const Icon(Icons.link_off_rounded, size: 16),
                      label: Text(l10n.centerRadiologists_terminateButton),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildAvailableTab() {
    final l10n = AppLocalizations.of(context)!;
    final list = _filteredAvailable;
    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => withCacheBypass(_load),
        child: ListView(
          children: [
            const SizedBox(height: 80),
            EmptyView(
              icon: Icons.person_search_rounded,
              title: l10n.centerRadiologists_noAvailableFound,
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => withCacheBypass(_load),
      child: ListView.separated(
        padding: const EdgeInsets.all(AppTheme.spacing),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
        itemBuilder: (context, index) {
          final r = list[index];
          return Container(
            padding: const EdgeInsets.all(AppTheme.spacing),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                _avatar(r.firstName),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.common_doctorNameLabel(r.fullName),
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        r.specialization.isNotEmpty
                            ? r.specialization.join(', ')
                            : l10n.centerRadiologists_generalRadiology,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.centerRadiologists_slotsAvailable(r.slots),
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _ratingBadge(r.rating, r.totalReviews),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => _contract(r),
                      child: Text(l10n.centerRadiologists_contractButton),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _avatar(String firstName) {
    return CircleAvatar(
      backgroundColor: AppColors.primary.withValues(alpha: 0.2),
      child: Text(
        firstName.isNotEmpty ? firstName[0].toUpperCase() : '?',
        style: const TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _ratingBadge(double rating, int totalReviews) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          children: [
            const Icon(Icons.star_rounded, color: AppColors.amber, size: 16),
            const SizedBox(width: 2),
            Text(
              rating.toStringAsFixed(1),
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        Text(
          l10n.centerRadiologists_reviewsCount(totalReviews),
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
      ],
    );
  }
}
