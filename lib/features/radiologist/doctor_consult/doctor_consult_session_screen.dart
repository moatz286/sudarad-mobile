import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/doctor_consult_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Chat-style thread for one [ConsultSession]: shows the doctor's question
/// and lets the radiologist reply with text and/or an attached file (e.g.
/// an annotated image).
class DoctorConsultSessionScreen extends StatefulWidget {
  final String sessionId;

  const DoctorConsultSessionScreen({super.key, required this.sessionId});

  @override
  State<DoctorConsultSessionScreen> createState() => _DoctorConsultSessionScreenState();
}

class _DoctorConsultSessionScreenState extends State<DoctorConsultSessionScreen> {
  final _api = DoctorConsultApi();
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  ConsultSessionDetail? _detail;
  bool _loading = true;
  String? _error;
  bool _sending = false;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await _api.getSession(widget.sessionId);
      setState(() {
        _detail = detail;
        _loading = false;
      });
      _scrollToBottom();
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(
            e, fallback: AppLocalizations.of(context)!.doctorConsultSession_loadError);
        _loading = false;
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _detail == null) return;
    setState(() => _sending = true);
    final previousText = text;
    _messageController.clear();
    try {
      final message = await _api.reply(widget.sessionId, text);
      setState(() {
        _detail = ConsultSessionDetail(
          session: _detail!.session,
          messages: [..._detail!.messages, message],
        );
      });
      _scrollToBottom();
    } catch (_) {
      _messageController.text = previousText;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.doctorConsultSession_sendFailed)));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _attach() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf', 'doc', 'docx'],
    );
    final path = result.isEmpty ? null : result.single.path;
    if (path == null || _detail == null) return;
    setState(() => _uploading = true);
    try {
      final message = await _api.uploadReply(widget.sessionId, path);
      setState(() {
        _detail = ConsultSessionDetail(
          session: _detail!.session,
          messages: [..._detail!.messages, message],
        );
      });
      _scrollToBottom();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.doctorConsultSession_uploadFailed)));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final session = _detail?.session;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(session?.doctorName ?? l10n.doctorConsultSession_title)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : Column(
                  children: [
                    Expanded(child: _buildMessages()),
                    _buildComposer(),
                  ],
                )),
    );
  }

  Widget _buildMessages() {
    final l10n = AppLocalizations.of(context)!;
    final messages = _detail?.messages ?? [];
    if (messages.isEmpty) {
      return Center(
        child: Text(l10n.doctorConsultSession_noMessagesYet,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
      );
    }
    return RefreshIndicator(
      onRefresh: () => withCacheBypass(_load),
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.all(AppTheme.spacing),
        itemCount: messages.length,
        itemBuilder: (context, index) {
          final msg = messages[index];
          final isMine = msg.isFromRadiologist;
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isMine)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(_detail!.session.doctorName,
                          style: const TextStyle(
                              color: AppColors.textMuted, fontSize: 10, fontWeight: FontWeight.w600)),
                    ),
                  if (msg.fileUrl != null) ...[
                    if (msg.isImage)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: CachedNetworkImage(
                          imageUrl: msg.fileUrl!,
                          width: 200,
                          fit: BoxFit.cover,
                          errorWidget: (context, url, error) => const Icon(Icons.broken_image_outlined),
                        ),
                      )
                    else
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.attach_file,
                              size: 16, color: isMine ? Colors.white : AppColors.textSecondary),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(msg.fileName ?? l10n.doctorConsultSession_attachmentFallback,
                                style: TextStyle(
                                    color: isMine ? Colors.white : AppColors.textSecondary, fontSize: 12)),
                          ),
                        ],
                      ),
                    if (msg.text.isNotEmpty) const SizedBox(height: 4),
                  ],
                  if (msg.text.isNotEmpty)
                    Text(msg.text,
                        style: TextStyle(color: isMine ? Colors.white : AppColors.textPrimary, fontSize: 13)),
                  const SizedBox(height: 2),
                  Text(KhartoumDateFormat.Hm().format(msg.sentAt),
                      style: TextStyle(
                          color: isMine ? Colors.white70 : AppColors.textMuted, fontSize: 10)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildComposer() {
    final l10n = AppLocalizations.of(context)!;
    final session = _detail?.session;
    if (session == null) return const SizedBox.shrink();
    if (!session.isActive) {
      return Container(
        padding: const EdgeInsets.all(AppTheme.spacing),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
        child: Text(l10n.doctorConsultSession_closed,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
      );
    }
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.all(AppTheme.spacing),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
        child: Row(
          children: [
            IconButton(
              onPressed: _uploading ? null : _attach,
              icon: _uploading
                  ? const SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.attach_file, color: AppColors.textMuted),
            ),
            Expanded(
              child: TextField(
                controller: _messageController,
                decoration: InputDecoration(
                  hintText: l10n.doctorConsultSession_typeMessageHint,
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
              onPressed: _sending ? null : _send,
              icon: const Icon(Icons.send, color: AppColors.primary),
            ),
          ],
        ),
      ),
    );
  }
}
