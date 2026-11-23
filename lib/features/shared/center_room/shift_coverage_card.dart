import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../core/api/center_room_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Localized short weekday name; [weekday] is Sunday = 0 … Saturday = 6.
String weekdayShortName(BuildContext context, int weekday) {
  // 2023-01-01 was a Sunday.
  return DateFormat.E(
    Localizations.localeOf(context).toString(),
  ).format(DateTime.utc(2023, 1, 1 + weekday));
}

/// Localized scan-type name for 'ALL', 'CT', 'MRI', 'XRAY' or 'FLUOROSCOPY'.
String scanTypeLabel(AppLocalizations l10n, String type) {
  switch (type) {
    case 'CT':
      return l10n.scanType_ct;
    case 'MRI':
      return l10n.scanType_mri;
    case 'XRAY':
      return l10n.scanType_xray;
    case 'FLUOROSCOPY':
      return l10n.scanType_fluoroscopy;
    default:
      return l10n.scanType_all;
  }
}

String hourLabel(int hour) => '${(hour % 24).toString().padLeft(2, '0')}:00';

/// Seven 24-hour bars showing how many members are on shift each hour, with
/// a plain sentence for every day that does not add up to exactly 24 hours.
class ShiftCoverageCard extends StatelessWidget {
  /// Coverage per scan type; a lone 'ALL' entry means the room has no
  /// scan-type-specific shifts.
  final Map<String, List<DayCoverage>> coverageByModality;

  const ShiftCoverageCard({super.key, required this.coverageByModality});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final types = coverageByModality.keys.toList();
    final showHeading = types.length > 1 || (types.isNotEmpty && types.first != 'ALL');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final type in types)
          _ShiftCoverageChart(
            coverage: coverageByModality[type]!,
            heading: showHeading
                ? l10n.centerRoom_coverageForType(scanTypeLabel(l10n, type))
                : null,
            idPrefix: type == 'ALL' ? '' : '$type-',
          ),
      ],
    );
  }
}

class _ShiftCoverageChart extends StatelessWidget {
  final List<DayCoverage> coverage;
  final String? heading;
  final String idPrefix;

  const _ShiftCoverageChart({
    required this.coverage,
    required this.heading,
    required this.idPrefix,
  });

  static const _covered = Color(0xFF10B981);
  static const _overlap = Color(0xFFF59E0B);
  static const _gap = Color(0xFFFCA5A5);

  @override
  Widget build(BuildContext context) {
    final days = coverage.where((day) => day.hours.length == 24).toList();
    if (days.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;

    Color cell(int count, bool dayHasShifts) {
      if (count == 0) return dayHasShifts ? _gap : AppColors.border;
      return count == 1 ? _covered : _overlap;
    }

    final notes = <Widget>[];
    for (final day in days) {
      if (!day.hasShifts) continue;
      final name = weekdayShortName(context, day.weekday);
      final String text;
      final Color color;
      if (day.uncoveredHours > 0) {
        text = l10n.centerRoom_coverageGap(name, day.uncoveredHours);
        color = const Color(0xFFB91C1C);
      } else if (day.overlapHours > 0) {
        text = l10n.centerRoom_coverageOverlap(name, day.overlapHours);
        color = const Color(0xFFB45309);
      } else {
        text = l10n.centerRoom_coverageFull(name);
        color = const Color(0xFF047857);
      }
      notes.add(
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            text,
            key: ValueKey('coverage-note-$idPrefix${day.weekday}'),
            style: TextStyle(color: color, fontSize: 11),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: AppTheme.spacing),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading ?? l10n.centerRoom_coverageTitle,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            l10n.centerRoom_coverageHint,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 8),
          for (final day in days)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  SizedBox(
                    width: 38,
                    child: Text(
                      weekdayShortName(context, day.weekday),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  Expanded(
                    // Time runs left-to-right whatever the UI language.
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: Row(
                          children: [
                            for (var hour = 0; hour < 24; hour++)
                              Expanded(
                                child: Container(
                                  height: 14,
                                  margin: const EdgeInsets.only(right: 0.5),
                                  color: cell(day.hours[hour], day.hasShifts),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ...notes,
        ],
      ),
    );
  }
}
