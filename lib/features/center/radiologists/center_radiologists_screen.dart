import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/api/centers_api.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';

class CenterRadiologistsScreen extends StatefulWidget {
  const CenterRadiologistsScreen({super.key});

  @override
  State<CenterRadiologistsScreen> createState() => _CenterRadiologistsScreenState();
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
        _error = friendlyErrorMessage(e, fallback: 'Failed to load radiologists');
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
      if (_specializationFilter != null && !r.specialization.contains(_specializationFilter)) return false;
      return true;
    }).toList();
  }

  List<RadiologistSearchResult> get _filteredAvailable {
    return (_available ?? []).where((r) {
      if (!_matchesSearch(r.fullName, r.email)) return false;
      if (_specializationFilter != null && !r.specialization.contains(_specializationFilter)) return false;
      return true;
    }).toList();
  }

  Future<void> _contract(RadiologistSearchResult r) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Contract radiologist'),
        content: Text('Add Dr. ${r.fullName} as a contracted radiologist for this center?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Contract')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _centersApi.createContract(_center!.id, r.id);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Dr. ${r.fullName} is now contracted')));
      }
      _load();
    } on Object catch (e) {
      final message = e.toString().contains('already')
          ? 'This radiologist is already contracted elsewhere.'
          : 'Failed to create contract.';
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _terminate(ContractedRadiologist r) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Terminate contract'),
        content: Text('End the contract with Dr. ${r.fullName}?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Terminate'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _centersApi.terminateContract(r.contractId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Contract terminated')));
      }
      _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Failed to terminate contract')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Radiologists'),
        actions: [
          if (!_loading && _error == null && _center?.isVerified == true)
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
        bottom: _loading || _error != null || _center?.isVerified != true
            ? null
            : TabBar(
                controller: _tabController,
                tabs: [
                  Tab(text: 'Contracted (${_contracted?.length ?? 0})'),
                  Tab(text: 'Available (${_available?.length ?? 0})'),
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
    final center = _center!;
    if (!center.isVerified) {
      return const EmptyView(
        icon: Icons.verified_outlined,
        title: 'Verification required',
        subtitle: 'Your center must be verified before you can manage contracted radiologists.',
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
                decoration: const InputDecoration(
                  hintText: 'Search by name or email',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              if (_specializations.isNotEmpty) ...[
                const SizedBox(height: AppTheme.gap),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _specChip('All', _specializationFilter == null, () => setState(() => _specializationFilter = null)),
                      for (final spec in _specializations)
                        _specChip(spec, _specializationFilter == spec, () => setState(() => _specializationFilter = spec)),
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
            children: [
              _buildContractedTab(),
              _buildAvailableTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _specChip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: AppColors.primary.withValues(alpha: 0.25),
        labelStyle: TextStyle(color: selected ? AppColors.primary : AppColors.textSecondary, fontSize: 12),
      ),
    );
  }

  Widget _buildContractedTab() {
    final list = _filteredContracted;
    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: const [
            SizedBox(height: 80),
            EmptyView(icon: Icons.people_outline_rounded, title: 'No contracted radiologists yet'),
          ],
        ),
      );
    }
    final dateFormat = DateFormat('MMM yyyy');
    return RefreshIndicator(
      onRefresh: _load,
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
                          Text('Dr. ${r.fullName}',
                              style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Text(r.email, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                        ],
                      ),
                    ),
                    _ratingBadge(r.rating, r.totalReviews),
                  ],
                ),
                const SizedBox(height: 10),
                if (r.specialization.isNotEmpty)
                  Text(r.specialization.join(', '),
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                const SizedBox(height: 6),
                Text(
                  'Contract: ${dateFormat.format(r.startDate)} – ${dateFormat.format(r.endDate)}',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => _terminate(r),
                    style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                    icon: const Icon(Icons.link_off_rounded, size: 16),
                    label: const Text('Terminate'),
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
    final list = _filteredAvailable;
    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: const [
            SizedBox(height: 80),
            EmptyView(icon: Icons.person_search_rounded, title: 'No available radiologists found'),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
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
                      Text('Dr. ${r.fullName}',
                          style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(
                        r.specialization.isNotEmpty ? r.specialization.join(', ') : 'General radiology',
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                      const SizedBox(height: 2),
                      Text('${r.slots} slots available',
                          style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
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
                      child: const Text('Contract'),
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
        style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _ratingBadge(double rating, int totalReviews) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          children: [
            const Icon(Icons.star_rounded, color: AppColors.amber, size: 16),
            const SizedBox(width: 2),
            Text(rating.toStringAsFixed(1),
                style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
          ],
        ),
        Text('$totalReviews reviews', style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
      ],
    );
  }
}
