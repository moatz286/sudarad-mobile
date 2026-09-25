import 'package:dio/dio.dart';
import 'dio_client.dart';

/// A radiologist's current study-capacity usage (see [SlotsApi.utilization]).
/// `activeStudies` is left as raw maps (each a `StudyClaim` with a nested
/// `study: {id, modality, deadline, center: {name}}`) rather than a full
/// model — the UI only ever reads those few nested fields directly.
class SlotUtilization {
  final int totalSlots;
  final int baseSlots;
  final int registrarBonusSlots;
  final int usedSlots;
  final int availableSlots;
  final double utilizationRate;
  final int completedToday;
  final String tier;
  final List<Map<String, dynamic>> activeStudies;

  SlotUtilization({
    required this.totalSlots,
    required this.baseSlots,
    required this.registrarBonusSlots,
    required this.usedSlots,
    required this.availableSlots,
    required this.utilizationRate,
    required this.completedToday,
    required this.tier,
    required this.activeStudies,
  });

  factory SlotUtilization.fromJson(Map<String, dynamic> json) => SlotUtilization(
        totalSlots: json['totalSlots'] as int? ?? 0,
        baseSlots: json['baseSlots'] as int? ?? 0,
        registrarBonusSlots: json['registrarBonusSlots'] as int? ?? 0,
        usedSlots: json['usedSlots'] as int? ?? 0,
        availableSlots: json['availableSlots'] as int? ?? 0,
        utilizationRate: (json['utilizationRate'] as num?)?.toDouble() ?? 0,
        completedToday: json['completedToday'] as int? ?? 0,
        tier: json['tier'] as String? ?? '',
        activeStudies: (json['activeStudies'] as List?)?.cast<Map<String, dynamic>>() ?? const [],
      );
}

/// One day's claim/completion counts (see [SlotsApi.history]). The
/// backend's per-day `earnings` field is a flat placeholder
/// (completions × 100), not real payout data, so it's dropped here — use
/// RadiologistApi.myPayouts for real figures.
class SlotHistoryDay {
  final DateTime date;
  final int claims;
  final int completions;

  SlotHistoryDay({required this.date, required this.claims, required this.completions});

  factory SlotHistoryDay.fromJson(Map<String, dynamic> json) => SlotHistoryDay(
        date: DateTime.parse(json['date'] as String),
        claims: json['claims'] as int? ?? 0,
        completions: json['completions'] as int? ?? 0,
      );
}

/// [SlotsApi.history]'s full response: totals over the window plus the
/// day-by-day breakdown.
class SlotHistory {
  final int totalClaims;
  final int totalCompletions;
  final List<SlotHistoryDay> dailyStats;

  SlotHistory({required this.totalClaims, required this.totalCompletions, required this.dailyStats});

  factory SlotHistory.fromJson(Map<String, dynamic> json) => SlotHistory(
        totalClaims: json['totalClaims'] as int? ?? 0,
        totalCompletions: json['totalCompletions'] as int? ?? 0,
        dailyStats: ((json['dailyStats'] as List?) ?? const [])
            .map((e) => SlotHistoryDay.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// Platform-wide marketplace counts shown to centers/admins (see
/// [SlotsApi.marketplaceOverview]). `averageWaitTime` is a hardcoded
/// backend placeholder, not real data — not surfaced in the UI.
class MarketplaceOverview {
  final int availableStudies;
  final int claimedStudies;
  final int urgentStudies;
  final int availableRadiologists;

  MarketplaceOverview({
    required this.availableStudies,
    required this.claimedStudies,
    required this.urgentStudies,
    required this.availableRadiologists,
  });

  factory MarketplaceOverview.fromJson(Map<String, dynamic> json) => MarketplaceOverview(
        availableStudies: json['availableStudies'] as int? ?? 0,
        claimedStudies: json['claimedStudies'] as int? ?? 0,
        urgentStudies: json['urgentStudies'] as int? ?? 0,
        availableRadiologists: json['availableRadiologists'] as int? ?? 0,
      );
}

/// Client for the `/slots/*` endpoints — a radiologist's own claim-capacity
/// detail (beyond the plain remaining-count `RadiologistApi.slots()`
/// already covers) and platform-wide marketplace counts for centers/admins.
class SlotsApi {
  final Dio _dio = DioClient.instance.dio;

  /// The caller's current slot usage, today's completions, and active
  /// (claimed, not yet completed) studies.
  Future<SlotUtilization> utilization() async {
    final response = await _dio.get('/slots/utilization');
    return SlotUtilization.fromJson((response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Day-by-day claim/completion counts for the last [days] days (default
  /// 30, matching the backend's own default).
  Future<SlotHistory> history({int days = 30}) async {
    final response = await _dio.get('/slots/history', queryParameters: {'days': days});
    return SlotHistory.fromJson((response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Platform-wide pending/claimed/urgent study counts and active
  /// radiologist count — a center's-eye view of marketplace activity.
  Future<MarketplaceOverview> marketplaceOverview() async {
    final response = await _dio.get('/slots/marketplace-overview');
    return MarketplaceOverview.fromJson((response.data['data'] ?? response.data) as Map<String, dynamic>);
  }
}
