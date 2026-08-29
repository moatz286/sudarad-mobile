import 'package:socket_io_client/socket_io_client.dart' as socket_io;
import '../api/dio_client.dart';
import 'storage_service.dart';

/// Wraps the `/collaboration` Socket.IO namespace. Transport is forced to
/// polling (not real WebSocket) to match the backend — Cloud Run rejects the
/// WS upgrade, so the server only accepts long-polling here.
class CollaborationSocketService {
  socket_io.Socket? _socket;
  final _storage = StorageService.instance;

  void Function()? onConnected;
  void Function(Map<String, dynamic> message)? onNewMessage;
  void Function(Map<String, dynamic> update)? onConsultationUpdated;
  void Function(String message)? onError;
  void Function()? onDisconnected;

  bool get isConnected => _socket?.connected ?? false;

  /// Opens the socket, authenticating via the current access token passed
  /// in the `auth` handshake payload (not a header, since Socket.IO auth
  /// is set at connect time). Auto-reconnects up to 4 times with a fixed
  /// 3s delay on drop. Fails silently into [onError] (rather than
  /// throwing) if there's no stored access token, since callers drive the
  /// UI off the callback fields rather than a returned value/exception.
  Future<void> connect() async {
    final token = await _storage.getAccessToken();
    if (token == null) {
      onError?.call('Not authenticated');
      return;
    }
    _socket = socket_io.io(
      '$apiBaseUrl/collaboration',
      socket_io.OptionBuilder()
          .setTransports(['polling'])
          .setAuth({'token': token})
          .enableReconnection()
          .setReconnectionAttempts(4)
          .setReconnectionDelay(3000)
          .build(),
    );
    _socket!.on('connected', (_) => onConnected?.call());
    _socket!.on('newMessage', (data) {
      if (data is Map) onNewMessage?.call(Map<String, dynamic>.from(data));
    });
    _socket!.on('consultationUpdated', (data) {
      if (data is Map) onConsultationUpdated?.call(Map<String, dynamic>.from(data));
    });
    _socket!.on('connect_error', (err) => onError?.call(err.toString()));
    _socket!.on('error', (err) => onError?.call(err.toString()));
    _socket!.on('disconnect', (_) => onDisconnected?.call());
  }

  /// Joins the Socket.IO room for a consultation, so [onNewMessage] and
  /// [onConsultationUpdated] start firing for it.
  void joinConsultation(String consultationId) =>
      _socket?.emit('joinConsultation', {'consultationId': consultationId});

  /// Leaves a consultation's room (call when navigating away from its chat
  /// screen to stop receiving events for it).
  void leaveConsultation(String consultationId) =>
      _socket?.emit('leaveConsultation', {'consultationId': consultationId});

  /// Sends a chat message into the consultation; the sender's own copy
  /// arrives back through [onNewMessage] like any other participant's.
  void sendMessage(String consultationId, String message) =>
      _socket?.emit('sendMessage', {'consultationId': consultationId, 'message': message});

  /// Disconnects and releases the underlying socket. Must be called (e.g.
  /// in a provider's `dispose`) to avoid leaking the connection and its
  /// reconnection timers.
  void dispose() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
  }
}
