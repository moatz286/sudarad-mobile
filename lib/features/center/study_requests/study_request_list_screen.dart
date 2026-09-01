import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/study_requests_api.dart';
import '../../../core/models/study_request.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/study_card.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Center-admin: lists the center's study requests, filterable by status.
class StudyRequestListScreen extends StatefulWidget {
  const StudyRequestListScreen({super.key});

  @override
  State<StudyRequestListScreen> createState() => _StudyRequestListScreenState();
}

class _StudyRequestListScreenState extends State<StudyRequestListScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _api = StudyRequestsApi();
  final _searchController = TextEditingController();

  List<StudyRequest>? _requests;
  String? _error;
  bool _loading = true;

  static const _tabs = [
    null,
    StudyRequestStatus.pending,
    StudyRequestStatus.uploaded,
    StudyRequestStatus.cancelled,
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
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
      final requests = await _api.list();
      if (!mounted) return;
      setState(() {
        _requests = requests;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(
          e,
          fallback: AppLocalizations.of(context)!.studyRequestList_loadError,
        );
        _loading = false;
      });
    }
  }

  List<StudyRequest> get _filtered {
    var list = _requests ?? [];
    final status = _tabs[_tabController.index];
    if (status != null) {
      list = list.where((r) => r.status == status).toList();
    }
    final query = _searchController.text.trim().toLowerCase();
    if (query.isNotEmpty) {
      list = list
          .where(
            (r) =>
                r.patientName.toLowerCase().contains(query) ||
                (r.patientId?.toLowerCase().contains(query) ?? false),
          )
          .toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.studyRequestList_title),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: [
            Tab(text: l10n.common_all),
            Tab(text: l10n.common_pending),
            Tab(text: l10n.studyRequestList_uploadedTab),
            Tab(text: l10n.studyRequestList_cancelledTab),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final created = await context.push<bool>(
            '/center/study-requests/new',
          );
          if (created == true) _load();
        },
        child: const Icon(Icons.add_rounded),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppTheme.spacing),
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: AppColors.textPrimary),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: l10n.studyRequestList_searchHint,
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const LoadingShimmerList()
                : _error != null
                ? ErrorView(message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: () => withCacheBypass(_load),
                    child: _filtered.isEmpty
                        ? ListView(
                            children: [
                              const SizedBox(height: 80),
                              EmptyView(
                                icon: Icons.assignment_outlined,
                                title: l10n.studyRequestList_emptyTitle,
                                subtitle: l10n.studyRequestList_emptySubtitle,
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(
                              AppTheme.spacing,
                              0,
                              AppTheme.spacing,
                              AppTheme.spacing,
                            ),
                            itemCount: _filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: AppTheme.gap),
                            itemBuilder: (context, index) {
                              final request = _filtered[index];
                              return StudyRequestCard(
                                request: request,
                                onTap: () async {
                                  await context.push(
                                    '/center/study-requests/${request.id}',
                                  );
                                  if (mounted) _load();
                                },
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
