import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../models/support_ticket.dart';
import '../models/ticket_message.dart';
import '../models/kb_article.dart';
import 'dio_client.dart';

/// One page of the `/support/tickets` list, with pagination metadata.
class PaginatedTickets {
  final List<SupportTicket> data;
  final int total;
  final int page;
  final int totalPages;

  PaginatedTickets({required this.data, required this.total, required this.page, required this.totalPages});
}

/// Client for the `/support/*` endpoints — help-center tickets, their
/// message threads, and the knowledge base.
class SupportApi {
  final Dio _dio = DioClient.instance.dio;

  /// Opens a new support ticket, optionally with attached device
  /// diagnostics/log excerpt (see [LogService.getRecentLogs]) and file
  /// attachment URLs (upload those first via [uploadAttachment]).
  Future<SupportTicket> createTicket({
    required TicketCategory category,
    TicketPriority priority = TicketPriority.normal,
    required String title,
    required String description,
    Map<String, dynamic>? deviceInfo,
    String? appLogs,
    List<String>? attachments,
  }) async {
    final response = await _dio.post('/support/tickets', data: {
      'category': category.toJson(),
      'priority': priority.toJson(),
      'title': title,
      'description': description,
      if (deviceInfo != null) 'deviceInfo': deviceInfo,
      if (appLogs != null) 'appLogs': appLogs,
      if (attachments != null) 'attachments': attachments,
    });
    return SupportTicket.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Paginated list of the current user's tickets, optionally filtered by
  /// [status]. Individually-malformed tickets in the response are skipped
  /// (logged, not thrown) rather than failing the whole page.
  Future<PaginatedTickets> getMyTickets({String? status, int page = 1, int limit = 20}) async {
    final response = await _dio.get('/support/tickets', queryParameters: {
      if (status != null) 'status': status,
      'page': page,
      'limit': limit,
    });
    final body = response.data as Map<String, dynamic>;
    final list = (body['data'] as List? ?? const []);
    final tickets = list
        .map((e) {
          try {
            return SupportTicket.fromJson(e as Map<String, dynamic>);
          } catch (e2) {
            debugPrint('SupportApi.getMyTickets: skipping malformed ticket ($e2)');
            return null;
          }
        })
        .whereType<SupportTicket>()
        .toList();
    final meta = body['meta'] as Map<String, dynamic>? ?? const {};
    return PaginatedTickets(
      data: tickets,
      total: meta['total'] as int? ?? tickets.length,
      page: meta['page'] as int? ?? page,
      totalPages: meta['totalPages'] as int? ?? 1,
    );
  }

  /// Fetches one ticket (including its full message thread) by id.
  Future<SupportTicket> getTicket(String id) async {
    final response = await _dio.get('/support/tickets/$id');
    return SupportTicket.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Posts a follow-up message onto an existing ticket.
  Future<TicketMessage> addMessage(String ticketId, String message, {List<String>? attachments}) async {
    final response = await _dio.post('/support/tickets/$ticketId/messages', data: {
      'message': message,
      if (attachments != null) 'attachments': attachments,
    });
    return TicketMessage.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Uploads a file to attach to a ticket/message, returning its hosted URL
  /// to reference in [createTicket]/[addMessage].
  Future<String> uploadAttachment(String ticketId, String filePath) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath),
    });
    final response = await _dio.post('/support/tickets/$ticketId/attachments', data: formData);
    final data = (response.data['data'] ?? response.data) as Map<String, dynamic>;
    return data['url'] as String;
  }

  /// Knowledge-base articles, optionally filtered by [category] or a
  /// [search] query. Malformed entries are skipped rather than failing the
  /// whole list, same as [getMyTickets].
  Future<List<KbArticle>> getKbArticles({String? category, String? search}) async {
    final response = await _dio.get('/support/kb', queryParameters: {
      if (category != null) 'category': category,
      if (search != null) 'search': search,
    });
    final list = (response.data['data'] ?? response.data) as List;
    return list
        .map((e) {
          try {
            return KbArticle.fromJson(e as Map<String, dynamic>);
          } catch (e2) {
            debugPrint('SupportApi.getKbArticles: skipping malformed article ($e2)');
            return null;
          }
        })
        .whereType<KbArticle>()
        .toList();
  }

  /// Fetches one knowledge-base article by its slug.
  Future<KbArticle> getKbArticle(String slug) async {
    final response = await _dio.get('/support/kb/$slug');
    return KbArticle.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Records the reader's "was this helpful?" feedback on an article.
  Future<void> markArticleHelpful(String slug, bool helpful) async {
    await _dio.post('/support/kb/$slug/helpful', data: {'helpful': helpful});
  }

  /// Reports agent health to the backend. Called every 5 minutes by
  /// [AgentHealthPingService] whenever a local agent has been discovered.
  /// Never throws into the caller — a failed ping must not disrupt anything else.
  /// Passes `skipAuth` since this can fire before/without a normal user
  /// session context being relevant — it's identified by [centerId] alone.
  Future<void> agentHealthPing({
    required String centerId,
    required String agentVersion,
    required Map<String, dynamic> methods,
    required Map<String, dynamic> queue,
    int unlinked = 0,
    DateTime? lastUploadAt,
  }) async {
    try {
      await _dio.post(
        '/support/agent-health',
        data: {
          'centerId': centerId,
          'agentVersion': agentVersion,
          'methods': methods,
          'queue': queue,
          'unlinked': unlinked,
          if (lastUploadAt != null) 'lastUploadAt': lastUploadAt.toIso8601String(),
        },
        options: Options(extra: {'skipAuth': true}),
      );
    } catch (e) {
      debugPrint('SupportApi.agentHealthPing failed (non-fatal): $e');
    }
  }
}
