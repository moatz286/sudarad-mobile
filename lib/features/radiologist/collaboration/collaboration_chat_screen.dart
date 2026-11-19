import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/collaboration_api.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/models/radiologist.dart';
import '../../../core/providers/notification_provider.dart';
import '../../../core/services/collaboration_socket_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Live chat thread for one [Consultation], connecting to
/// [CollaborationSocketService] for realtime messages while also loading
/// the existing history via [CollaborationApi].
///
/// Only [consultationId] is required: opened from the inbox the consultation
/// and radiologist id are passed along to paint instantly, but a deep link,
/// push tap or notification tap carries just the id, so the screen always
/// (re)loads the consultation itself and resolves who "me" is from the
/// radiologist profile when it wasn't handed one.
class CollaborationChatScreen extends ConsumerStatefulWidget {
  final String consultationId;
  final Consultation? consultation;
  final String? myRadiologistId;

  const CollaborationChatScreen({
    super.key,
    required this.consultationId,
    this.consultation,
    this.myRadiologistId,
  });

  @override
  ConsumerState<CollaborationChatScreen> createState() => _CollaborationChatScreenState();
}

class _CollaborationChatScreenState extends ConsumerState<CollaborationChatScreen> {
  final _api = CollaborationApi();
  final _radiologistApi = RadiologistApi();
  final _socket = CollaborationSocketService();
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  Consultation? _consultationOrNull;
  String? _myRadiologistId;
  bool _loading = true;
  bool _forbidden = false;
  String? _loadError;
  final List<ChatMessage> _liveMessages = [];
  bool _connected = false;
  bool _accepting = false;
  bool _resolving = false;
  bool _rating = false;

  // Only read once [_loading] is false and no load error is showing.
  Consultation get _consultation => _consultationOrNull!;

  bool get _isConsultant => _consultation.consultingRadiologist.id == _myRadiologistId;
  bool get _isRequester => _consultation.requestingRadiologist.id == _myRadiologistId;
  bool get _accepted => _consultation.response != null && _consultation.response!.isNotEmpty;

  /// The consultant's image access ends when the consultation is resolved
  /// (the API enforces this too); the requester keeps whatever access their
  /// own claim on the study gives them.
  bool get _canViewImages => !(_isConsultant && _consultation.isResolved);

  /// "Accepted" is how the app records acceptance; any other text is the
  /// consultant's final answer.
  String? get _finalAnswer {
    final r = _consultation.response;
    return (r == null || r.isEmpty || r == 'Accepted') ? null : r;
  }

  @override
  void initState() {
    super.initState();
    _consultationOrNull = widget.consultation;
    _myRadiologistId = widget.myRadiologistId;
    _loading = widget.consultation == null || widget.myRadiologistId == null;
    _load(initial: true);
    _connectSocket();
    // Opening the chat clears its unread notifications however we got here.
    ref.read(notificationProvider.notifier).markConsultationRead(widget.consultationId);
  }

  /// Loads (or refreshes) the consultation and, if needed, who "me" is.
  /// A silent refresh — or any load that already has something to show — keeps
  /// what's on screen when it fails. [initial] is for initState, where
  /// setState isn't allowed (the loading flag is already set there).
  Future<void> _load({bool silent = false, bool initial = false}) async {
    if (!silent && !initial && mounted) {
      setState(() {
        _loading = _consultationOrNull == null || _myRadiologistId == null;
        _loadError = null;
        _forbidden = false;
      });
    }
    try {
      final results = await Future.wait([
        _api.getById(widget.consultationId),
        if (_myRadiologistId == null) _radiologistApi.myProfile(),
      ]);
      if (!mounted) return;
      setState(() {
        _consultationOrNull = results[0] as Consultation;
        if (results.length > 1) _myRadiologistId = (results[1] as RadiologistProfile).id;
        // The refreshed consultation already contains every persisted message.
        _liveMessages.clear();
        _loading = false;
      });
    } catch (e) {
      final haveSomethingToShow = _consultationOrNull != null && _myRadiologistId != null;
      if (!mounted || silent || haveSomethingToShow) return;
      setState(() {
        _loading = false;
        _forbidden = e is DioException && e.response?.statusCode == 403;
        _loadError = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.collabChat_loadFailed);
      });
    }
  }

  Future<void> _connectSocket() async {
    _socket.onConnected = () {
      if (!mounted) return;
      setState(() => _connected = true);
      _socket.joinConsultation(widget.consultationId);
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
    // The other party accepted / answered / resolved: re-read the consultation.
    _socket.onConsultationUpdated = (_) => _load(silent: true);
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
      await _api.respond(_consultation.id, response: 'Accepted', isResolved: false);
      await _load(silent: true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.collabChat_acceptFailed)));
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
      await _api.resolve(_consultation.id);
      await _load(silent: true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.collabChat_resolveFailed)));
      }
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  Future<void> _rate(int stars) async {
    setState(() => _rating = true);
    try {
      await _api.rate(_consultation.id, stars);
      await _load(silent: true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.collabChat_rateFailed)));
      }
    } finally {
      if (mounted) setState(() => _rating = false);
    }
  }

  @override
  void dispose() {
    _socket.leaveConsultation(widget.consultationId);
    _socket.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_loading || _consultationOrNull == null || _myRadiologistId == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: Text(l10n.collabChat_titleFallback)),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ErrorView(
                message: _forbidden ? l10n.collabChat_noAccess : (_loadError ?? l10n.collabChat_loadFailed),
                onRetry: _load,
              ),
      );
    }
    final otherParty = _isConsultant ? _consultation.requestingRadiologist : _consultation.consultingRadiologist;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(otherParty.name.isEmpty ? l10n.collabChat_titleFallback : otherParty.name),
        actions: [
          if (_canViewImages)
            IconButton(
              tooltip: l10n.collabChat_viewCase,
              icon: const Icon(Icons.image_search_rounded),
              onPressed: _openCase,
            ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 16),
            child: Center(
              child: Row(
                children: [
                  Icon(Icons.circle, size: 8, color: _connected ? AppColors.success : AppColors.textMuted),
                  const SizedBox(width: 4),
                  Text(_connected ? l10n.collabChat_live : l10n.collabChat_offline,
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                ],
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
          Expanded(child: _buildBody()),
          _buildFooter(),
        ],
      )),
    );
  }

  /// Opens the study in the read-only viewer (no report action).
  void _openCase() => context.push('/radiologist/consultation-viewer/${_consultation.studyId}');

  /// Modality · center, plus the "view case" button (or the notice that image
  /// access ended). Shown above the request while the consultant decides.
  Widget _buildCaseCard(AppLocalizations l10n) {
    final summary = [
      if (_consultation.studyModality != null && _consultation.studyModality!.isNotEmpty) _consultation.studyModality!,
      if (_consultation.centerName != null && _consultation.centerName!.isNotEmpty) _consultation.centerName!,
    ].join(' · ');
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
          Text(l10n.collabChat_caseTitle,
              style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
          if (summary.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(summary, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          ],
          if (_consultation.studyDescription != null && _consultation.studyDescription!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(_consultation.studyDescription!,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ],
          const SizedBox(height: 4),
          Text(l10n.collabChat_readOnlyNote, style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
          const SizedBox(height: AppTheme.gap),
          if (_canViewImages)
            OutlinedButton.icon(
              onPressed: _openCase,
              icon: const Icon(Icons.image_search_rounded, size: 18),
              label: Text(l10n.collabChat_viewCase),
            )
          else
            Text(l10n.collabChat_imagesEnded, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    if (_isConsultant && !_accepted) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacing),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildCaseCard(l10n),
              const SizedBox(height: AppTheme.spacing),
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
                child: Text(_accepting ? l10n.collabChat_accepting : l10n.collabChat_acceptAndStartChat),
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
              _buildCaseCard(l10n),
              const SizedBox(height: AppTheme.spacing),
              Text(l10n.collabChat_awaitingResponse,
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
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

    final answer = _finalAnswer;
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(AppTheme.spacing),
      itemCount: allMessages.length + (answer != null ? 1 : 0),
      itemBuilder: (context, index) {
        if (answer != null && index == allMessages.length) {
          return Container(
            margin: const EdgeInsets.only(bottom: AppTheme.gap),
            padding: const EdgeInsets.all(AppTheme.spacing),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.collabChat_consultantAnswer(_consultation.consultingRadiologist.name),
                    style: const TextStyle(color: AppColors.success, fontSize: 11, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(answer, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13)),
              ],
            ),
          );
        }
        final msg = allMessages[index];
        final isMine = msg.radiologistId == _myRadiologistId;
        return Align(
          alignment: isMine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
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
    final l10n = AppLocalizations.of(context)!;
    if (_consultation.isResolved) {
      return Container(
        padding: const EdgeInsets.all(AppTheme.spacing),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.collabChat_resolved,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
            if (_isConsultant) ...[
              const SizedBox(height: 4),
              Text(l10n.collabChat_imagesEnded, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ],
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
              Text(l10n.collabChat_yourRating(_consultation.consultationRating!),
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
                      hintText: _connected ? l10n.collabChat_typeMessageHint : l10n.collabChat_connectingHint,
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
                  child: Text(_resolving ? l10n.collabChat_resolving : l10n.collabChat_markResolved,
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
