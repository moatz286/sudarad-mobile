import 'package:flutter/material.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';

class CenterRadiologistsScreen extends StatefulWidget {
  const CenterRadiologistsScreen({super.key});

  @override
  State<CenterRadiologistsScreen> createState() => _CenterRadiologistsScreenState();
}

class _CenterRadiologistsScreenState extends State<CenterRadiologistsScreen> {
  final _api = RadiologistApi();
  List<RadiologistSearchResult>? _radiologists;
  bool _loading = true;
  String? _error;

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
      final radiologists = await _api.search();
      setState(() {
        _radiologists = radiologists;
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Failed to load radiologists';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Radiologists')),
      body: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: (_radiologists ?? []).isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 80),
                            EmptyView(
                              icon: Icons.people_outline_rounded,
                              title: 'No radiologists found',
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(AppTheme.spacing),
                          itemCount: _radiologists!.length,
                          separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
                          itemBuilder: (context, index) {
                            final r = _radiologists![index];
                            return Container(
                              padding: const EdgeInsets.all(AppTheme.spacing),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: AppColors.primary.withValues(alpha: 0.2),
                                    child: Text(
                                      r.firstName.isNotEmpty ? r.firstName[0].toUpperCase() : '?',
                                      style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('Dr. ${r.firstName} ${r.lastName}',
                                            style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                                        const SizedBox(height: 2),
                                        Text(
                                          r.specialization.isNotEmpty ? r.specialization.join(', ') : 'General radiology',
                                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(Icons.star_rounded, color: AppColors.amber, size: 16),
                                          const SizedBox(width: 2),
                                          Text(r.rating.toStringAsFixed(1),
                                              style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                                        ],
                                      ),
                                      Text('${r.totalReviews} reviews',
                                          style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}
