import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/api/second_opinion_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import 'second_opinion_list_screen.dart' show secondOpinionStatusColor;

class SecondOpinionDetailScreen extends StatefulWidget {
  final SecondOpinion item;

  const SecondOpinionDetailScreen({super.key, required this.item});

  @override
  State<SecondOpinionDetailScreen> createState() => _SecondOpinionDetailScreenState();
}

class _SecondOpinionDetailScreenState extends State<SecondOpinionDetailScreen> {
  final _api = SecondOpinionApi();
  late SecondOpinion _item;
  bool _loading = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleStart() async {
    setState(() => _loading = true);
    try {
      final updated = await _api.start(_item.id);
      if (mounted) setState(() => _item = updated);
      _changed = true;
    } catch (_) {
      _showError('Failed to start. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openRespondSheet() async {
    final updated = await showModalBottomSheet<SecondOpinion>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.cardRadius)),
      ),
      builder: (context) => _RespondSheet(item: _item),
    );
    if (updated != null && mounted) {
      setState(() => _item = updated);
      _changed = true;
    }
  }

  Future<void> _openSubmitSheet() async {
    final updated = await showModalBottomSheet<SecondOpinion>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.cardRadius)),
      ),
      builder: (context) => _SubmitSheet(item: _item),
    );
    if (updated != null && mounted) {
      setState(() => _item = updated);
      _changed = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('Second Opinion')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTheme.spacing),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: AppTheme.spacing),
              if (_item.reason != null && _item.reason!.isNotEmpty) _buildSection('Reason', _item.reason!),
              if (_item.specificQuestions != null && _item.specificQuestions!.isNotEmpty)
                _buildSection('Specific Questions', _item.specificQuestions!, italic: true),
              if (_item.report != null) _buildReport(),
              const SizedBox(height: AppTheme.spacing * 1.5),
              _buildAction(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final statusColor = secondOpinionStatusColor(_item.status);
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacing),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(_item.modality ?? 'Second opinion',
                    style: const TextStyle(
                        color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(_item.status,
                    style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Requested by ${_item.requestingCenter.name}',
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          if (_item.price != null) ...[
            const SizedBox(height: 4),
            Text('Offered: \$${_item.price!.toStringAsFixed(0)}',
                style: const TextStyle(color: AppColors.primary, fontSize: 13, fontWeight: FontWeight.w600)),
          ],
          if (_item.expiresAt != null) ...[
            const SizedBox(height: 4),
            Text(
              _item.isExpired
                  ? 'Expired'
                  : 'Expires ${DateFormat.yMMMd().format(_item.expiresAt!)}',
              style: TextStyle(
                  color: _item.isExpired ? AppColors.danger : AppColors.textMuted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSection(String title, String content, {bool italic = false}) {
    return Padding(
      padding: const EdgeInsets.only(top: AppTheme.gap),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppTheme.spacing),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius - 4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(content,
                style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    fontStyle: italic ? FontStyle.italic : FontStyle.normal)),
          ],
        ),
      ),
    );
  }

  Widget _buildReport() {
    final report = _item.report!;
    return Padding(
      padding: const EdgeInsets.only(top: AppTheme.gap),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppTheme.spacing),
        decoration: BoxDecoration(
          color: AppColors.success.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AppTheme.cardRadius - 4),
          border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Submitted Opinion',
                style: TextStyle(color: AppColors.success, fontSize: 12, fontWeight: FontWeight.w700)),
            if (report.content != null) ...[
              const SizedBox(height: 6),
              Text(report.content!, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            ],
            if (report.impression != null && report.impression!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Impression: ${report.impression}',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            ],
            if (report.agreement != null) ...[
              const SizedBox(height: 6),
              Text('Agreement: ${report.agreement}',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAction() {
    if (_loading) return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    switch (_item.status) {
      case 'PENDING':
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton(onPressed: _openRespondSheet, child: const Text('Respond')),
        );
      case 'ACCEPTED':
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton(onPressed: _handleStart, child: const Text('Start')),
        );
      case 'IN_PROGRESS':
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton(onPressed: _openSubmitSheet, child: const Text('Submit Opinion')),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _RespondSheet extends StatefulWidget {
  final SecondOpinion item;

  const _RespondSheet({required this.item});

  @override
  State<_RespondSheet> createState() => _RespondSheetState();
}

class _RespondSheetState extends State<_RespondSheet> {
  final _api = SecondOpinionApi();
  final _messageController = TextEditingController();
  final _counterOfferController = TextEditingController();
  bool _accept = true;
  bool _submitting = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final counterOffer = double.tryParse(_counterOfferController.text.trim());
      final updated = await _api.respond(
        widget.item.id,
        accept: _accept,
        message: _messageController.text.trim(),
        counterOffer: _accept ? counterOffer : null,
      );
      if (mounted) Navigator.of(context).pop(updated);
    } catch (_) {
      setState(() => _error = 'Failed to respond. Please try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          AppTheme.spacing, AppTheme.spacing, AppTheme.spacing, MediaQuery.of(context).viewInsets.bottom + AppTheme.spacing),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Respond to Request',
              style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: AppTheme.spacing),
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: const Text('Accept'),
                  selected: _accept,
                  onSelected: (_) => setState(() => _accept = true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: const Text('Reject'),
                  selected: !_accept,
                  onSelected: (_) => setState(() => _accept = false),
                ),
              ),
            ],
          ),
          if (_accept) ...[
            const SizedBox(height: AppTheme.gap),
            TextField(
              controller: _counterOfferController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Counter-offer price (optional)'),
            ),
          ],
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _messageController,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
          ],
          const SizedBox(height: AppTheme.spacing),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: Text(_submitting ? 'Sending...' : (_accept ? 'Accept & Send' : 'Reject & Send')),
            ),
          ),
        ],
      ),
    );
  }
}

class _SubmitSheet extends StatefulWidget {
  final SecondOpinion item;

  const _SubmitSheet({required this.item});

  @override
  State<_SubmitSheet> createState() => _SubmitSheetState();
}

class _SubmitSheetState extends State<_SubmitSheet> {
  final _api = SecondOpinionApi();
  final _contentController = TextEditingController();
  final _impressionController = TextEditingController();
  final _recommendationsController = TextEditingController();
  String _agreement = 'AGREE';
  int _confidence = 3;
  bool _submitting = false;
  String? _error;

  Future<void> _submit() async {
    if (_contentController.text.trim().isEmpty) {
      setState(() => _error = 'Report content is required.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final updated = await _api.submit(
        widget.item.id,
        content: _contentController.text.trim(),
        impression: _impressionController.text.trim(),
        agreement: _agreement,
        confidenceLevel: _confidence,
        recommendations: _recommendationsController.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(updated);
    } catch (_) {
      setState(() => _error = 'Failed to submit. Please try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          AppTheme.spacing, AppTheme.spacing, AppTheme.spacing, MediaQuery.of(context).viewInsets.bottom + AppTheme.spacing),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Submit Opinion',
                style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: AppTheme.spacing),
            TextField(
              controller: _contentController,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Report Content *'),
            ),
            const SizedBox(height: AppTheme.gap),
            TextField(
              controller: _impressionController,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Impression (optional)'),
            ),
            const SizedBox(height: AppTheme.gap),
            DropdownButtonFormField<String>(
              initialValue: _agreement,
              decoration: const InputDecoration(labelText: 'Agreement with original report'),
              items: const [
                DropdownMenuItem(value: 'AGREE', child: Text('Agree')),
                DropdownMenuItem(value: 'PARTIALLY_AGREE', child: Text('Partially agree')),
                DropdownMenuItem(value: 'DISAGREE', child: Text('Disagree')),
              ],
              onChanged: (v) => setState(() => _agreement = v ?? 'AGREE'),
            ),
            const SizedBox(height: AppTheme.gap),
            Text('Confidence: $_confidence / 5',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            Slider(
              value: _confidence.toDouble(),
              min: 1,
              max: 5,
              divisions: 4,
              label: '$_confidence',
              onChanged: (v) => setState(() => _confidence = v.round()),
            ),
            TextField(
              controller: _recommendationsController,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Recommendations (optional)'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
            ],
            const SizedBox(height: AppTheme.spacing),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                child: Text(_submitting ? 'Submitting...' : 'Submit'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
