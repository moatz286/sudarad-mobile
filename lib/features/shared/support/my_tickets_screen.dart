import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/support_api.dart';
import '../../../core/models/support_ticket.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Lists the current user's support tickets, filterable by status.
class MyTicketsScreen extends StatefulWidget {
  const MyTicketsScreen({super.key});

  @override
  State<MyTicketsScreen> createState() => _MyTicketsScreenState();
}

class _MyTicketsScreenState extends State<MyTicketsScreen> with SingleTickerProviderStateMixin {
  final _api = SupportApi();
  late final TabController _tabController;
  List<SupportTicket> _tickets = [];
  bool _loading = true;
  String? _error;

  static const _tabCount = 3;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabCount, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) _load();
    });
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final status = switch (_tabController.index) {
        1 => 'RESOLVED',
        _ => null,
      };
      final result = await _api.getMyTickets(status: status, limit: 50);
      var tickets = result.data;
      if (_tabController.index == 0) {
        tickets = tickets.where((t) => t.status != TicketStatus.resolved && t.status != TicketStatus.closed).toList();
      }
      setState(() { _tickets = tickets; _loading = false; });
    } catch (e) {
      setState(() { _error = AppLocalizations.of(context)!.myTickets_failedToLoad; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.myTickets_title),
        bottom: TabBar(controller: _tabController, tabs: [
          Tab(text: l10n.myTickets_tabOpen),
          Tab(text: l10n.myTickets_tabResolved),
          Tab(text: l10n.common_all),
        ]),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/support/new');
          _load();
        },
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n.myTickets_newTicket),
      ),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: () => withCacheBypass(_load),
                  child: _tickets.isEmpty
                      ? ListView(
                          children: [
                            const SizedBox(height: 80),
                            EmptyView(
                              icon: Icons.confirmation_number_outlined,
                              title: switch (_tabController.index) {
                                1 => l10n.myTickets_noResolvedTicketsYet,
                                _ => l10n.myTickets_noOpenTickets,
                              },
                              subtitle: l10n.myTickets_tapNewTicketSubtitle,
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(AppTheme.spacing),
                          itemCount: _tickets.length,
                          separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
                          itemBuilder: (context, index) => _TicketCard(
                            ticket: _tickets[index],
                            onTap: () async {
                              await context.push('/support/tickets/${_tickets[index].id}');
                              _load();
                            },
                          ),
                        ),
                )),
    );
  }
}

class _TicketCard extends StatelessWidget {
  final SupportTicket ticket;
  final VoidCallback onTap;

  const _TicketCard({required this.ticket, required this.onTap});

  Color get _priorityColor => switch (ticket.priority) {
        TicketPriority.urgent => AppColors.danger,
        TicketPriority.high => AppColors.amber,
        TicketPriority.normal => AppColors.primary,
        TicketPriority.low => AppColors.textMuted,
      };

  Color get _statusColor => switch (ticket.status) {
        TicketStatus.resolved => AppColors.success,
        TicketStatus.closed => AppColors.textMuted,
        TicketStatus.waitingForCenter => AppColors.amber,
        _ => AppColors.primary,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return GestureDetector(
      onTap: onTap,
      child: Container(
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
                Text(ticket.ticketNumber,
                    style: const TextStyle(color: AppColors.primary, fontFamily: 'monospace', fontSize: 12)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: _priorityColor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(999)),
                  child: Text(ticket.priority.label(l10n), style: TextStyle(color: _priorityColor, fontSize: 11, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(ticket.title,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 15)),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: _statusColor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(999)),
                  child: Text(ticket.status.label(l10n), style: TextStyle(color: _statusColor, fontSize: 11, fontWeight: FontWeight.w600)),
                ),
                const Spacer(),
                Text(ticket.timeAgo, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
