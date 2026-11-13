import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../l10n/generated/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Extra reports-list filters the web page offers beyond status:
/// modality (free text) and a created-date range.
class ReportFilters {
  final String modality;
  final DateTime? from;
  final DateTime? to;

  const ReportFilters({this.modality = '', this.from, this.to});

  static const empty = ReportFilters();

  bool get isActive => modality.trim().isNotEmpty || from != null || to != null;

  static final _fmt = DateFormat('yyyy-MM-dd', 'en');
  String? get startDate => from == null ? null : _fmt.format(from!);
  /// Backend compares `createdAt <= endDate`, and a bare date means midnight,
  /// so send end-of-day to include reports created on the chosen day.
  String? get endDate => to == null ? null : '${_fmt.format(to!)}T23:59:59.999';
}

/// Bottom sheet for editing [ReportFilters]. Resolves to the new filters, or
/// null if dismissed.
class ReportFiltersSheet extends StatefulWidget {
  final ReportFilters initial;

  const ReportFiltersSheet({super.key, required this.initial});

  static Future<ReportFilters?> show(BuildContext context, ReportFilters initial) {
    return showModalBottomSheet<ReportFilters>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (_) => ReportFiltersSheet(initial: initial),
    );
  }

  @override
  State<ReportFiltersSheet> createState() => _ReportFiltersSheetState();
}

class _ReportFiltersSheetState extends State<ReportFiltersSheet> {
  late final TextEditingController _modality =
      TextEditingController(text: widget.initial.modality);
  late DateTime? _from = widget.initial.from;
  late DateTime? _to = widget.initial.to;

  @override
  void dispose() {
    _modality.dispose();
    super.dispose();
  }

  Future<void> _pick(bool isFrom) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (isFrom ? _from : _to) ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1),
    );
    if (picked != null) setState(() => isFrom ? _from = picked : _to = picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fmt = DateFormat.yMMMd(Localizations.localeOf(context).toString());
    return Padding(
      padding: EdgeInsets.fromLTRB(
          AppTheme.spacing, AppTheme.spacing, AppTheme.spacing,
          AppTheme.spacing + MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.reportFilters_title,
                style: const TextStyle(
                    color: AppColors.textPrimary, fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: AppTheme.gap),
            TextField(
              controller: _modality,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                labelText: l10n.reportFilters_modality,
                hintText: l10n.reportFilters_modalityHint,
              ),
            ),
            const SizedBox(height: AppTheme.gap),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pick(true),
                    child: Text(_from == null
                        ? l10n.reportFilters_from
                        : '${l10n.reportFilters_from}: ${fmt.format(_from!)}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pick(false),
                    child: Text(_to == null
                        ? l10n.reportFilters_to
                        : '${l10n.reportFilters_to}: ${fmt.format(_to!)}'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.spacing),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, ReportFilters.empty),
                    child: Text(l10n.reportFilters_clear),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(
                      context,
                      ReportFilters(modality: _modality.text.trim(), from: _from, to: _to),
                    ),
                    child: Text(l10n.reportFilters_apply),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
