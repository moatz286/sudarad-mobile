import 'package:dio/dio.dart';
import 'dio_client.dart';

/// The center's prepaid payment period, if any is active or pending. Null
/// [billingPeriodDays] means legacy pay-per-study, not on a plan at all.
class BillingAccount {
  final bool onPlan;
  final int? billingPeriodDays;
  final int? requestedBillingPeriodDays;
  final String billingPlanStatus;
  final DateTime? billingPlanRequestedAt;
  final DateTime? billingPlanReviewedAt;
  final String? billingPlanRejectionReason;
  final double balance;
  final double amountDue;
  final DateTime? nextPaymentDueAt;
  final DateTime? paymentOverdueSince;
  final DateTime? uploadsBlockedFrom;
  final bool uploadsBlocked;
  final int graceDays;

  BillingAccount({
    required this.onPlan,
    this.billingPeriodDays,
    this.requestedBillingPeriodDays,
    required this.billingPlanStatus,
    this.billingPlanRequestedAt,
    this.billingPlanReviewedAt,
    this.billingPlanRejectionReason,
    required this.balance,
    required this.amountDue,
    this.nextPaymentDueAt,
    this.paymentOverdueSince,
    this.uploadsBlockedFrom,
    required this.uploadsBlocked,
    required this.graceDays,
  });

  factory BillingAccount.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(String? v) => v == null ? null : DateTime.tryParse(v);
    return BillingAccount(
      onPlan: json['onPlan'] as bool? ?? false,
      billingPeriodDays: json['billingPeriodDays'] as int?,
      requestedBillingPeriodDays: json['requestedBillingPeriodDays'] as int?,
      billingPlanStatus: json['billingPlanStatus'] as String? ?? 'PENDING_APPROVAL',
      billingPlanRequestedAt: parseDate(json['billingPlanRequestedAt'] as String?),
      billingPlanReviewedAt: parseDate(json['billingPlanReviewedAt'] as String?),
      billingPlanRejectionReason: json['billingPlanRejectionReason'] as String?,
      balance: (json['balance'] as num?)?.toDouble() ?? 0,
      amountDue: (json['amountDue'] as num?)?.toDouble() ?? 0,
      nextPaymentDueAt: parseDate(json['nextPaymentDueAt'] as String?),
      paymentOverdueSince: parseDate(json['paymentOverdueSince'] as String?),
      uploadsBlockedFrom: parseDate(json['uploadsBlockedFrom'] as String?),
      uploadsBlocked: json['uploadsBlocked'] as bool? ?? false,
      graceDays: json['graceDays'] as int? ?? 3,
    );
  }
}

/// One balance-affecting event on a center's billing ledger — a top-up, a
/// per-study charge, a refund, or a manual adjustment. [amount] is signed
/// (positive = credit, negative = charge).
class LedgerEntry {
  final String id;
  final String type;
  final double amount;
  final double balanceAfter;
  final String? note;
  final DateTime createdAt;

  LedgerEntry({
    required this.id,
    required this.type,
    required this.amount,
    required this.balanceAfter,
    this.note,
    required this.createdAt,
  });

  factory LedgerEntry.fromJson(Map<String, dynamic> json) => LedgerEntry(
        id: json['id'] as String,
        type: json['type'] as String? ?? '',
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        balanceAfter: (json['balanceAfter'] as num?)?.toDouble() ?? 0,
        note: json['note'] as String?,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
      );
}

/// One page of a center's ledger (see [BillingApi.myLedger]).
class LedgerPage {
  final List<LedgerEntry> data;
  final int total;
  final int page;
  final int totalPages;

  LedgerPage({required this.data, required this.total, required this.page, required this.totalPages});

  factory LedgerPage.fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] as Map<String, dynamic>? ?? {};
    return LedgerPage(
      data: ((json['data'] as List?) ?? const [])
          .map((e) => LedgerEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: meta['total'] as int? ?? 0,
      page: meta['page'] as int? ?? 1,
      totalPages: meta['totalPages'] as int? ?? 1,
    );
  }
}

/// The 3/7/10-day prepaid periods a center can choose between (see
/// [BillingApi.requestPlan]) — matches the backend's own
/// BILLING_PERIOD_OPTIONS.
const kBillingPeriodOptions = [3, 7, 10];

/// Client for the `/billing/center/me*` endpoints — a center's own prepaid
/// billing account, balance ledger, and payment-period plan. (The
/// system-admin/accountant-facing `/billing/centers*` and
/// `/billing/radiologist-rates*` endpoints have no mobile role that can
/// reach them and aren't covered here.)
class BillingApi {
  final Dio _dio = DioClient.instance.dio;

  /// The calling center's billing account: balance, plan, amount due, next
  /// payment day, and whether uploads are currently paused for non-payment.
  Future<BillingAccount> myAccount() async {
    final response = await _dio.get('/billing/center/me');
    return BillingAccount.fromJson((response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// The calling center's balance history, newest first, paginated.
  ///
  /// Unlike every other single-object endpoint on this client, this one's
  /// response has `data` (the array) and `meta` (pagination) as siblings
  /// on the envelope itself — not nested one level deeper — because the
  /// backend's TransformInterceptor unwraps a `{ data, meta }` service
  /// return value onto the envelope rather than double-nesting it. So
  /// [LedgerPage.fromJson] needs the whole envelope, not
  /// `response.data['data']` (which is just the raw array here and would
  /// crash the `as Map<String, dynamic>` cast the other methods use).
  Future<LedgerPage> myLedger({int page = 1}) async {
    final response = await _dio.get('/billing/center/me/ledger', queryParameters: {'page': page});
    return LedgerPage.fromJson(response.data as Map<String, dynamic>);
  }

  /// Requests a 3, 7, or 10-day prepaid payment period (see
  /// [kBillingPeriodOptions]). Takes effect once a system admin approves
  /// it — until then the center stays on pay-per-study.
  Future<BillingAccount> requestPlan(int periodDays) async {
    final response = await _dio.post('/billing/center/me/plan', data: {'periodDays': periodDays});
    return BillingAccount.fromJson((response.data['data'] ?? response.data) as Map<String, dynamic>);
  }
}
