import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/api/support_api.dart';
import '../../../core/models/support_ticket.dart';
import '../../../core/models/ticket_message.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Detail/thread view of one [SupportTicket]: its info, SLA status, and
/// message history, with the ability to post a follow-up message.
class TicketDetailScreen extends StatefulWidget {
  final String ticketId;
  const TicketDetailScreen({super.key, required this.ticketId});

  @override
  State<TicketDetailScreen> createState() => _TicketDetailScreenState();
}

class _TicketDetailScreenState extends State<TicketDetailScreen> {
  final _api = SupportApi();
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  SupportTicket? _ticket;
  bool _loading = true;
  bool _sending = false;
  bool _infoExpanded = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _pollTimer = Timer.periodic(const Duration(seconds: 30), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final ticket = await _api.getTicket(widget.ticketId);
      if (!mounted) return;
      final grew = _ticket != null && ticket.messages.length > _ticket!.messages.length;
      setState(() { _ticket = ticket; _loading = false; });
      if (grew) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
      }
    } catch (_) {
      if (!silent && mounted) setState(() => _loading = false);
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _ticket == null) return;
    setState(() => _sending = true);
    _messageController.clear();
    try {
      await _api.addMessage(_ticket!.id, text);
      await _load();
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Color _statusColor(TicketStatus status) => switch (status) {
        TicketStatus.resolved => AppColors.success,
        TicketStatus.closed => AppColors.textMuted,
        TicketStatus.waitingForCenter => AppColors.amber,
        _ => AppColors.primary,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_loading && _ticket == null) {
      return const Scaffold(backgroundColor: AppColors.background, body: Center(child: CircularProgressIndicator()));
    }
    if (_ticket == null) {
      return Scaffold(backgroundColor: AppColors.background, body: Center(child: Text(l10n.ticketDetail_ticketNotFound, style: const TextStyle(color: AppColors.textSecondary))));
    }

    final ticket = _ticket!;
    final visibleMessages = ticket.messages.where((m) => !m.isInternal).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(ticket.ticketNumber, style: const TextStyle(fontFamily: 'monospace', fontSize: 16)),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 16),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: _statusColor(ticket.status).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(999)),
                child: Text(ticket.status.label(l10n), style: TextStyle(color: _statusColor(ticket.status), fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ],
      ),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: Column(
        children: [
          _InfoCard(ticket: ticket, expanded: _infoExpanded, onToggle: () => setState(() => _infoExpanded = !_infoExpanded)),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(AppTheme.spacing),
              itemCount: visibleMessages.length,
              itemBuilder: (context, index) => _MessageBubble(message: visibleMessages[index]),
            ),
          ),
          if (ticket.status != TicketStatus.closed) _MessageInput(controller: _messageController, sending: _sending, onSend: _send),
        ],
      )),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final SupportTicket ticket;
  final bool expanded;
  final VoidCallback onToggle;

  const _InfoCard({required this.ticket, required this.expanded, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return GestureDetector(
      onTap: onToggle,
      child: Container(
        margin: const EdgeInsets.fromLTRB(AppTheme.spacing, AppTheme.spacing, AppTheme.spacing, 0),
        padding: const EdgeInsets.all(12),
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
                Expanded(
                  child: Text(ticket.title, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                Icon(expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: AppColors.textMuted),
              ],
            ),
            if (expanded) ...[
              const SizedBox(height: 8),
              Text(l10n.ticketDetail_categoryLabel(ticket.category.label(l10n)), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              Text(l10n.ticketDetail_priorityLabel(ticket.priority.label(l10n)), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              Text(l10n.ticketDetail_createdLabel(KhartoumDateFormat('MMM d, y h:mm a').format(ticket.createdAt)), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              if (ticket.responseDeadline != null && ticket.status == TicketStatus.open)
                Text(l10n.ticketDetail_respondByLabel(KhartoumDateFormat('MMM d, h:mm a').format(ticket.responseDeadline!)), style: const TextStyle(color: AppColors.amber, fontSize: 12)),
            ],
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final TicketMessage message;
  const _MessageBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isOwn = message.isFromCenter;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: isOwn ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          Flexible(
            child: Column(
              crossAxisAlignment: isOwn ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isOwn ? AppColors.primary : AppColors.surfaceAlt,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: const Radius.circular(16),
                      bottomLeft: Radius.circular(isOwn ? 16 : 4),
                      bottomRight: Radius.circular(isOwn ? 4 : 16),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!isOwn)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(l10n.ticketDetail_supportSenderName, style: const TextStyle(color: AppColors.cyan, fontSize: 10, fontWeight: FontWeight.w700)),
                        ),
                      Text(message.message, style: TextStyle(color: isOwn ? Colors.white : AppColors.textPrimary, fontSize: 14)),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                Text(KhartoumDateFormat('h:mm a').format(message.createdAt), style: const TextStyle(color: AppColors.textMuted, fontSize: 10)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageInput extends StatelessWidget {
  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  const _MessageInput({required this.controller, required this.sending, required this.onSend});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: const BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.border))),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(hintText: l10n.ticketDetail_messageHint, isDense: true),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: sending ? null : onSend,
              icon: sending
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
