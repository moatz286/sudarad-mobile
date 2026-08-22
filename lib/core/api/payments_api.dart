import 'package:dio/dio.dart';
import 'dio_client.dart';

class Payment {
  final String id;
  final String purpose;
  final double amount;
  final String currency;
  final String status;
  final String? maskedAccountId;
  final String? referenceId;
  final String? transactionId;
  final String? lastResponseMessage;
  final String? studyId;
  final String? secondOpinionId;
  final String? plan;
  final int confirmAttempts;
  final int attemptsRemaining;
  final DateTime? paidAt;
  final DateTime createdAt;

  Payment({
    required this.id,
    required this.purpose,
    required this.amount,
    required this.currency,
    required this.status,
    this.maskedAccountId,
    this.referenceId,
    this.transactionId,
    this.lastResponseMessage,
    this.studyId,
    this.secondOpinionId,
    this.plan,
    required this.confirmAttempts,
    required this.attemptsRemaining,
    this.paidAt,
    required this.createdAt,
  });

  bool get isCompleted => status == 'COMPLETED';

  factory Payment.fromJson(Map<String, dynamic> json) => Payment(
        id: json['id'] as String,
        purpose: json['purpose'] as String,
        amount: (json['amount'] as num).toDouble(),
        currency: json['currency'] as String? ?? 'SDG',
        status: json['status'] as String,
        maskedAccountId: json['maskedAccountId'] as String?,
        referenceId: json['referenceId'] as String?,
        transactionId: json['transactionId'] as String?,
        lastResponseMessage: json['lastResponseMessage'] as String?,
        studyId: json['studyId'] as String?,
        secondOpinionId: json['secondOpinionId'] as String?,
        plan: json['plan'] as String?,
        confirmAttempts: json['confirmAttempts'] as int? ?? 0,
        attemptsRemaining: json['attemptsRemaining'] as int? ?? 0,
        paidAt: json['paidAt'] != null ? DateTime.tryParse(json['paidAt'] as String) : null,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
      );
}

class PaymentsApi {
  final Dio _dio = DioClient.instance.dio;

  Payment _unwrap(Response response) =>
      Payment.fromJson((response.data['data'] ?? response.data) as Map<String, dynamic>);

  Future<Payment> initiateStudyPayment(String studyId, String accountId) async {
    final response = await _dio.post('/payments/study/initiate', data: {
      'studyId': studyId,
      'accountId': accountId,
    });
    return _unwrap(response);
  }

  Future<Payment> initiateSecondOpinionPayment(String secondOpinionId, String accountId) async {
    final response = await _dio.post('/payments/second-opinion/initiate', data: {
      'secondOpinionId': secondOpinionId,
      'accountId': accountId,
    });
    return _unwrap(response);
  }

  Future<Payment> initiateLibrarySubscriptionPayment(String plan, String accountId) async {
    final response = await _dio.post('/payments/library-subscription/initiate', data: {
      'plan': plan,
      'accountId': accountId,
    });
    return _unwrap(response);
  }

  Future<Payment> confirmPayment(String paymentId, String otp) async {
    final response = await _dio.post('/payments/$paymentId/confirm', data: {'otp': otp});
    return _unwrap(response);
  }

  Future<Payment> checkPaymentStatus(String paymentId) async {
    final response = await _dio.post('/payments/$paymentId/check-status');
    return _unwrap(response);
  }
}

/// Bravo (and other backend) errors arrive as `{message: {message: "...", ...}}`
/// or `{message: "..."}` — mirrors sudarad-frontend's src/lib/utils.ts
/// getErrorMessage so the same human-facing OTP/payment failure text
/// (invalid OTP, insufficient funds, etc.) surfaces here too.
String paymentErrorMessage(Object error, String fallback) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map) {
      final msg = data['message'];
      if (msg is String) return msg;
      if (msg is Map && msg['message'] is String) return msg['message'] as String;
    }
  }
  return fallback;
}
