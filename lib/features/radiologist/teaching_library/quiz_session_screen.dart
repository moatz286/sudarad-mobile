import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../core/api/teaching_library_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Runs a quiz over a set of [LibraryQuestion]s one at a time, tracking the
/// running score.
class QuizSessionScreen extends StatefulWidget {
  final String category;
  final List<LibraryQuestion> questions;

  const QuizSessionScreen({super.key, required this.category, required this.questions});

  @override
  State<QuizSessionScreen> createState() => _QuizSessionScreenState();
}

class _QuizSessionScreenState extends State<QuizSessionScreen> {
  late List<LibraryQuestion> _questions;
  int _index = 0;
  int _correctCount = 0;
  String? _selectedOptionId;

  @override
  void initState() {
    super.initState();
    _questions = List.of(widget.questions)..shuffle();
  }

  bool get _finished => _index >= _questions.length;

  void _selectOption(LibraryQuestion q, String optionId) {
    if (_selectedOptionId != null) return;
    final option = q.options.firstWhere((o) => o.id == optionId);
    setState(() {
      _selectedOptionId = optionId;
      if (option.isCorrect) _correctCount++;
    });
  }

  void _next() {
    setState(() {
      _index++;
      _selectedOptionId = null;
    });
  }

  void _retry() {
    setState(() {
      _questions = List.of(widget.questions)..shuffle();
      _index = 0;
      _correctCount = 0;
      _selectedOptionId = null;
    });
  }

  Color _difficultyColor(String difficulty) {
    switch (difficulty.toUpperCase()) {
      case 'HARD':
        return AppColors.danger;
      case 'EASY':
        return AppColors.success;
      case 'MEDIUM':
        return AppColors.amber;
      default:
        return AppColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(widget.category)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: _finished ? _buildResults() : _buildQuestion()),
    );
  }

  Widget _buildResults() {
    final l10n = AppLocalizations.of(context)!;
    final total = _questions.length;
    final pct = total == 0 ? 0 : ((_correctCount / total) * 100).round();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacing),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.emoji_events_outlined, size: 56, color: AppColors.amber),
            const SizedBox(height: AppTheme.spacing),
            Text('$_correctCount / $total',
                style: const TextStyle(
                    color: AppColors.textPrimary, fontSize: 32, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(l10n.quizSession_percentCorrect(pct),
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 14)),
            const SizedBox(height: AppTheme.spacing * 1.5),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton(onPressed: _retry, child: Text(l10n.quizSession_retryTopic)),
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.quizSession_backToTopics),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuestion() {
    final l10n = AppLocalizations.of(context)!;
    final q = _questions[_index];
    final answered = _selectedOptionId != null;
    final difficultyColor = _difficultyColor(q.difficulty);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppTheme.spacing, AppTheme.gap, AppTheme.spacing, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.quizSession_questionProgress(_index + 1, _questions.length),
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: _index / _questions.length,
                  backgroundColor: AppColors.surfaceAlt,
                  color: AppColors.primary,
                  minHeight: 4,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppTheme.spacing),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: difficultyColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(q.difficulty,
                          style: TextStyle(
                              color: difficultyColor, fontSize: 11, fontWeight: FontWeight.w600)),
                    ),
                    for (final tag in q.tags)
                      Chip(
                        label: Text(tag, style: const TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                  ],
                ),
                const SizedBox(height: AppTheme.gap),
                Text(q.question,
                    style: const TextStyle(
                        color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
                if (q.imageUrl != null && q.imageUrl!.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.gap),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius - 4),
                    child: CachedNetworkImage(
                      imageUrl: q.imageUrl!,
                      width: double.infinity,
                      height: 160,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => Container(height: 160, color: AppColors.surfaceAlt),
                      errorWidget: (context, url, error) => Container(
                        height: 160,
                        color: AppColors.surfaceAlt,
                        child: const Icon(Icons.broken_image_outlined, color: AppColors.textMuted),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppTheme.spacing),
                for (final option in q.options)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _OptionRow(
                      option: option,
                      answered: answered,
                      selected: option.id == _selectedOptionId,
                      onTap: answered ? null : () => _selectOption(q, option.id),
                    ),
                  ),
                if (answered && q.explanation != null && q.explanation!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(AppTheme.gap),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(AppTheme.cardRadius - 4),
                    ),
                    child: Text(
                      q.explanation!,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.4),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppTheme.spacing, 0, AppTheme.spacing, AppTheme.spacing),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: answered ? _next : null,
                child: Text(_index == _questions.length - 1 ? l10n.quizSession_seeResults : l10n.common_next),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _OptionRow extends StatelessWidget {
  final LibraryQuestionOption option;
  final bool answered;
  final bool selected;
  final VoidCallback? onTap;

  const _OptionRow({
    required this.option,
    required this.answered,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Color background = AppColors.surfaceAlt;
    Color border = AppColors.border;
    IconData icon = Icons.circle_outlined;
    Color iconColor = AppColors.textSecondary;

    if (answered) {
      if (option.isCorrect) {
        background = AppColors.success.withValues(alpha: 0.12);
        border = AppColors.success;
        icon = Icons.check_circle;
        iconColor = AppColors.success;
      } else if (selected) {
        background = AppColors.danger.withValues(alpha: 0.12);
        border = AppColors.danger;
        icon = Icons.cancel;
        iconColor = AppColors.danger;
      }
    }

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: iconColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(option.text,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            ),
          ],
        ),
      ),
    );
  }
}
