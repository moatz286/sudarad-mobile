import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/api/dio_client.dart';

const _secureStorageChannel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

/// `DioClient`'s request interceptor reads the access token via
/// `StorageService` (`flutter_secure_storage`) before every call, which
/// hits a real platform channel with no native implementation in the test
/// harness. Stubs it to behave like an empty, no-op store — every `*Api`
/// test needs this even though it never touches storage directly.
void mockSecureStorageChannel() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_secureStorageChannel, (call) async {
    switch (call.method) {
      case 'read':
        return null;
      case 'readAll':
        return <String, String>{};
      case 'containsKey':
        return false;
      case 'write':
      case 'delete':
      case 'deleteAll':
        return null;
      default:
        return null;
    }
  });
}

/// One recorded request, captured for assertions in tests.
class RecordedRequest {
  final String method;
  final String path;
  final Map<String, dynamic> queryParameters;
  final dynamic data;

  RecordedRequest({
    required this.method,
    required this.path,
    required this.queryParameters,
    required this.data,
  });
}

/// A minimal, dependency-free [HttpClientAdapter] fake: every request is
/// recorded (so a test can assert on method/path/body), and each call
/// returns whatever [responses] provides next (or a `{data: {}}` 200 default
/// if the queue is empty). Swapped onto [DioClient.instance.dio] for the
/// duration of a test via [installFakeAdapter] — this is the real,
/// singleton `Dio` every `*Api` class already reads via `DioClient.instance`,
/// so no production code changes are needed to make it testable.
class FakeHttpClientAdapter implements HttpClientAdapter {
  final List<RecordedRequest> requests = [];
  final List<ResponseBody Function(RequestOptions options)> responses = [];

  /// Queues a canned JSON response (wrapped in the backend's `{data: ...}`
  /// envelope, matching every real endpoint) for the next request.
  void queueJson(dynamic data, {int statusCode = 200}) {
    responses.add((options) => ResponseBody.fromString(
          jsonEncode({'data': data}),
          statusCode,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ));
  }

  /// Queues a raw error response (e.g. a validation failure), not wrapped
  /// in `{data: ...}`.
  void queueError(Map<String, dynamic> body, {int statusCode = 400}) {
    responses.add((options) => ResponseBody.fromString(
          jsonEncode(body),
          statusCode,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ));
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(RecordedRequest(
      method: options.method,
      path: options.path,
      queryParameters: options.queryParameters,
      data: options.data,
    ));
    if (responses.isEmpty) {
      return ResponseBody.fromString(
        jsonEncode({'data': <String, dynamic>{}}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return responses.removeAt(0)(options);
  }

  @override
  void close({bool force = false}) {}
}

/// Installs [FakeHttpClientAdapter] onto the app's real `Dio` singleton and
/// returns it. Call in `setUp`; the singleton persists across tests in the
/// same process, so each test gets a fresh adapter instance rather than
/// relying on a previous test's leftover queued responses/recordings.
FakeHttpClientAdapter installFakeAdapter() {
  mockSecureStorageChannel();
  final adapter = FakeHttpClientAdapter();
  DioClient.instance.dio.httpClientAdapter = adapter;
  return adapter;
}
