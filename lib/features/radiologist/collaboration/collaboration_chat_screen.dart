import 'package:flutter/material.dart';
import '../../../core/api/collaboration_api.dart';
import '../../../core/services/collaboration_socket_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';

class CollaborationChatScreen extends StatefulWidget {
  final Consultation consultation;
  final String myRadiologistId;

  const CollaborationChatScreen({
    super.key,
    required this.consultation,
    required this.myRadiologistId,
  });

  @override
  State<CollaborationChatScreen> createState() => _CollaborationChatScreenState();
}

class _CollaborationChatScreenState extends State<CollaborationChatScreen> {
  final _api = CollaborationApi();
  final _socket = CollaborationSocketService();
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  late Consultation _consultation;
  final List<ChatMessage> _liveMessages = [];
  bool _connected = false;
  bool _accepting = false;
  bool _resolving = false;
  bool _rating = false;

  bool get _isConsultant => _consultation.consultingRadiologist.id == widget.myRadiologistId;
  bool get _isRequester => _consultation.requestingRadiologist.id == widget.myRadiologistId;
  bool get _accepted => _consultation.response != null && _consultation.response!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _consultation = widget.consultation;
    _connectSocket();
  }

  Future<void> _connectSocket() async {
    _socket.onConnected = () {
      if (!mounted) return;
      setState(() => _connected = true);
      _socket.joinConsultation(_consultation.id);
    };
    _socket.onNewMessage = (data) {
      if (!mounted) return;
      final messageData = data['message'] as Map<String, dynamic>?;
      if (messageData == null) return;
      setState(() {
        _liveMessages.add(ChatMessage(
          text: messageData['text'] as String? ?? '',
          sentAt: DateTime.tryParse(messageData['sentAt'] as String? ?? '') ?? DateTime.now(),
          radiologistId: data['senderId'] as String?,
        ));
      });
      _scrollToBottom();
    };
    _socket.onDisconnected = () {
      if (mounted) setState(() => _connected = false);
    };
    _socket.onError = (_) {
      if (mounted) setState(() => _connected = false);
    };
    await _socket.connect();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _accept() async {
    setState(() => _accepting = true);
    try {
      final updated = await _api.respond(_consultation.id, response: 'Accepted', isResolved: false);
      if (mounted) setState(() => _consultation = updated);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Failed to accept. Please try again.')));
      }
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  void _send() {
    final text = _messageController.text.trim();
    if (text.isEmpty || !_connected) return;
    _socket.sendMessage(_consultation.id, text);
    _messageController.clear();
  }

  Future<void> _resolve() async {
    setState(() => _resolving = true);
    try {
      final updated = await _api.resolve(_consultation.id);
      if (mounted) setState(() => _consultation = updated);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Failed to resolve. Please try again.')));
      }
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  Future<void> _rate(int stars) async {
    setState(() => _rating = true);
    try {
      final updated = await _api.rate(_consultation.id, stars);
      if (mounted) setState(() => _consultation = updated);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Failed to rate. Please try again.')));
      }
    } finally {
      if (mounted) setState(() => _rating = false);
    }
  }

  @override
  void dispose() {
    _socket.leaveConsultation(_consultation.id);
    _socket.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final otherParty = _isConsultant ? _consultation.requestingRadiologist : _consultation.consultingRadiologist;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(otherParty.name.isEmpty ? 'Consultation' : otherParty.name),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Row(
                children: [
                  Icon(Icons.circle, size: 8, color: _connected ? AppColors.success : AppColors.textMuted),
                  const SizedBox(width: 4),
                  Text(_connected ? 'Live' : 'Offline',
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                ],
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _buildBody()),
          _buildFooter(),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isConsultant && !_accepted) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacing),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_consultation.message != null && _consultation.message!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(AppTheme.spacing),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(_consultation.message!,
                      style: const TextStyle(color: AppColors.textSecondary)),
                ),
              const SizedBox(height: AppTheme.spacing),
              ElevatedButton(
                onPressed: _accepting ? null : _accept,
                child: Text(_accepting ? 'Accepting...' : 'Accept & Start Chat'),
              ),
            ],
          ),
        ),
      );
    }
    if (_isRequester && !_accepted) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacing),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Awaiting response...',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
              if (_consultation.message != null && _consultation.message!.isNotEmpty) ...[
                const SizedBox(height: AppTheme.gap),
                Container(
                  padding: const EdgeInsets.all(AppTheme.spacing),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(_consultation.message!,
                      style: const TextStyle(color: AppColors.textSecondary)),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final allMessages = <ChatMessage>[
      if (_consultation.message != null && _consultation.message!.isNotEmpty)
        ChatMessage(
          text: _consultation.message!,
          sentAt: _consultation.createdAt,
          radiologistId: _consultation.requestingRadiologist.id,
        ),
      ..._consultation.chatMessages,
      ..._liveMessages,
    ];

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(AppTheme.spacing),
      itemCount: allMessages.length,
      itemBuilder: (context, index) {
        final msg = allMessages[index];
        final isMine = msg.radiologistId == widget.myRadiologistId;
        return Align(
          alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(bottom: AppTheme.gap),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
            decoration: BoxDecoration(
              color: isMine ? AppColors.primary : AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: isMine ? null : Border.all(color: AppColors.border),
            ),
            child: Text(msg.text,
                style: TextStyle(color: isMine ? Colors.white : AppColors.textPrimary, fontSize: 13)),
          ),
        );
      },
    );
  }

  Widget _buildFooter() {
    if (_consultation.isResolved) {
      return Container(
        padding: const EdgeInsets.all(AppTheme.spacing),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Consultation resolved',
                style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            if (_isRequester && _consultation.consultationRating == null) ...[
              const SizedBox(height: 8),
              Row(
                children: List.generate(5, (i) {
                  final star = i + 1;
                  return IconButton(
                    onPressed: _rating ? null : () => _rate(star),
                    icon: const Icon(Icons.star_border, color: AppColors.amber),
                  );
                }),
              ),
            ] else if (_consultation.consultationRating != null) ...[
              const SizedBox(height: 8),
              Text('Your rating: ${_consultation.consultationRating}/5',
                  style: const TextStyle(color: AppColors.amber, fontSize: 12)),
            ],
          ],
        ),
      );
    }
    if (!_accepted) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.all(AppTheme.spacing),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    enabled: _connected,
                    decoration: InputDecoration(
                      hintText: _connected ? 'Type a message...' : 'Connecting...',
                      isDense: true,
                      filled: true,
                      fillColor: AppColors.surface,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: _connected ? _send : null,
                  icon: const Icon(Icons.send, color: AppColors.primary),
                ),
              ],
            ),
            if (_isRequester)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextButton(
                  onPressed: _resolving ? null : _resolve,
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0)),
                  child: Text(_resolving ? 'Resolving...' : 'Mark as resolved',
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
