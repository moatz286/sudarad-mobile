import 'package:dio/dio.dart';
import 'dio_client.dart';

/// A Bravo-processed payment for a study, second opinion, or teaching
/// library subscription, including its OTP-confirmation attempt state.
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

  /// Whether Bravo has confirmed the payment as settled.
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

/// Client for the `/payments/*` endpoints — Bravo mobile-money payment
/// initiation, OTP confirmation, and status polling. Everyone pays from the
/// wallet saved on their profile — no payment call sends a wallet number.
class PaymentsApi {
  final Dio _dio = DioClient.instance.dio;

  Payment _unwrap(Response response) =>
      Payment.fromJson((response.data['data'] ?? response.data) as Map<String, dynamic>);

  /// Starts a payment for a study (e.g. a center paying for a report).
  /// Bravo sends an OTP to the account holder; complete with [confirmPayment].
  /// The center's saved wallet is debited — no wallet number is sent.
  Future<Payment> initiateStudyPayment(String studyId) async {
    final response = await _dio.post('/payments/study/initiate', data: {
      'studyId': studyId,
    });
    return _unwrap(response);
  }

  /// Starts payment for a second-opinion request.
  Future<Payment> initiateSecondOpinionPayment(String secondOpinionId) async {
    final response = await _dio.post('/payments/second-opinion/initiate', data: {
      'secondOpinionId': secondOpinionId,
    });
    return _unwrap(response);
  }

  /// Starts a top-up of the calling center's prepaid billing balance (see
  /// BillingApi) for [amount] SDG, debited from the center's saved wallet.
  Future<Payment> initiateCenterTopup(double amount) async {
    final response = await _dio.post('/payments/center-topup/initiate', data: {
      'amount': amount,
    });
    return _unwrap(response);
  }

  /// Saves the center's Bravo wallet number on its profile; every center
  /// payment then uses it.
  Future<void> saveCenterWallet(String accountId) async {
    await _dio.patch('/centers/my', data: {'walletAccountId': accountId});
  }

  /// Starts payment for a teaching library subscription [plan].
  /// Debited from the radiologist's saved wallet — no wallet number is sent.
  Future<Payment> initiateLibrarySubscriptionPayment(String plan) async {
    final response = await _dio.post('/payments/library-subscription/initiate', data: {
      'plan': plan,
    });
    return _unwrap(response);
  }

  /// Starts proof of wallet ownership: Bravo sends a code to the wallet saved
  /// on the profile for a 1 SDG charge that is refunded once it is confirmed.
  Future<Payment> initiateWalletVerification() async {
    final response = await _dio.post('/payments/wallet/verify/initiate');
    return _unwrap(response);
  }

  /// Saves the radiologist's Bravo wallet on their profile; subscriptions are
  /// paid from it (and payouts credited to it).
  Future<void> saveRadiologistWallet(String accountId) async {
    await _dio.patch('/radiologists/my-profile', data: {'bravoWalletId': accountId});
  }

  /// Confirms a pending payment with the OTP the payer received from Bravo.
  /// [Payment.attemptsRemaining] tracks how many more wrong-OTP attempts
  /// are allowed before the payment is abandoned.
  Future<Payment> confirmPayment(String paymentId, String otp) async {
    final response = await _dio.post('/payments/$paymentId/confirm', data: {'otp': otp});
    return _unwrap(response);
  }

  /// Re-polls Bravo for a payment's current status — used when the app
  /// isn't sure whether a confirm actually went through (e.g. after a
  /// network error mid-confirm).
  Future<Payment> checkPaymentStatus(String paymentId) async {
    final response = await _dio.post('/payments/$paymentId/check-status');
    return _unwrap(response);
  }
}

/// Extracts a user-facing message from a payment-related error.
///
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
