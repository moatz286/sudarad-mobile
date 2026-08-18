import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/support_api.dart';
import '../../../core/models/support_ticket.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';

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

  static const _tabs = ['Open', 'Resolved', 'All'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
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
      setState(() { _error = 'Failed to load tickets'; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('My Tickets'),
        bottom: TabBar(controller: _tabController, tabs: _tabs.map((t) => Tab(text: t)).toList()),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/support/new');
          _load();
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Ticket'),
      ),
      body: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _tickets.isEmpty
                      ? ListView(
                          children: [
                            const SizedBox(height: 80),
                            EmptyView(
                              icon: Icons.confirmation_number_outlined,
                              title: switch (_tabController.index) {
                                1 => 'No resolved tickets yet',
                                _ => 'No open tickets',
                              },
                              subtitle: 'Tap "New Ticket" if you need help with something.',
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
                ),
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
                  child: Text(ticket.priority.label, style: TextStyle(color: _priorityColor, fontSize: 11, fontWeight: FontWeight.w600)),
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
                  child: Text(ticket.status.label, style: TextStyle(color: _statusColor, fontSize: 11, fontWeight: FontWeight.w600)),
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
