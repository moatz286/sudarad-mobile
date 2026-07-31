import 'package:flutter/material.dart';
import '../../../core/api/centers_api.dart';
import '../../../core/constants/modality_subtypes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';

class CenterPricingScreen extends StatefulWidget {
  const CenterPricingScreen({super.key});

  @override
  State<CenterPricingScreen> createState() => _CenterPricingScreenState();
}

class _CenterPricingScreenState extends State<CenterPricingScreen> {
  final _api = CentersApi();
  MedicalCenter? _center;
  List<CenterPricingItem>? _pricing;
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
      final center = await _api.myCenter();
      List<CenterPricingItem> pricing = [];
      if (center.isVerified) {
        pricing = await _api.getPricing(center.id);
      }
      setState(() {
        _center = center;
        _pricing = pricing;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(e, fallback: 'Failed to load pricing');
        _loading = false;
      });
    }
  }

  Future<void> _openAddDialog() async {
    final center = _center!;
    final pricedKeys = (_pricing ?? []).map((p) => '${p.modality}|${p.modalitySubtype}').toSet();
    final added = await showDialog<bool>(
      context: context,
      builder: (context) => _PricingFormDialog(
        centerId: center.id,
        api: _api,
        pricedKeys: pricedKeys,
      ),
    );
    if (added == true) _load();
  }

  Future<void> _openEditDialog(CenterPricingItem item) async {
    final center = _center!;
    final pricedKeys = (_pricing ?? [])
        .where((p) => p.id != item.id)
        .map((p) => '${p.modality}|${p.modalitySubtype}')
        .toSet();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _PricingFormDialog(
        centerId: center.id,
        api: _api,
        pricedKeys: pricedKeys,
        existing: item,
      ),
    );
    if (saved == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Pricing'),
        actions: [
          if (!_loading && _error == null && _center?.isVerified == true)
            IconButton(
              onPressed: _openAddDialog,
              icon: const Icon(Icons.add),
            ),
        ],
      ),
      body: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _buildBody(),
    );
  }

  Widget _buildBody() {
    final center = _center!;
    if (!center.isVerified) {
      return const EmptyView(
        icon: Icons.verified_outlined,
        title: 'Verification required',
        subtitle: 'Your center must be verified before you can set service pricing.',
      );
    }
    final pricing = _pricing ?? [];
    if (pricing.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: const [
            SizedBox(height: 80),
            EmptyView(
              icon: Icons.sell_outlined,
              title: 'No pricing set yet',
              subtitle: 'Tap + to add pricing for a modality and subtype.',
            ),
          ],
        ),
      );
    }
    final grouped = <String, List<CenterPricingItem>>{};
    for (final item in pricing) {
      grouped.putIfAbsent(item.modality, () => []).add(item);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(AppTheme.spacing),
        children: [
          for (final modality in grouped.keys) ...[
            Text(modality,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: AppTheme.gap),
            for (final item in grouped[modality]!)
              InkWell(
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                onTap: () => _openEditDialog(item),
                child: Container(
                  margin: const EdgeInsets.only(bottom: AppTheme.gap),
                  padding: const EdgeInsets.all(AppTheme.spacing),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.modalitySubtype,
                                style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            Text('${item.price.toStringAsFixed(0)} SDG',
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: (item.isApproved ? AppColors.success : AppColors.amber).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          item.isApproved ? 'Approved' : 'Pending',
                          style: TextStyle(
                            color: item.isApproved ? AppColors.success : AppColors.amber,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: AppTheme.gap),
          ],
        ],
      ),
    );
  }
}

class _PricingFormDialog extends StatefulWidget {
  final String centerId;
  final CentersApi api;
  final Set<String> pricedKeys;
  final CenterPricingItem? existing;

  const _PricingFormDialog({
    required this.centerId,
    required this.api,
    required this.pricedKeys,
    this.existing,
  });

  @override
  State<_PricingFormDialog> createState() => _PricingFormDialogState();
}

class _PricingFormDialogState extends State<_PricingFormDialog> {
  String? _modality;
  String? _subtype;
  late final _priceController =
      TextEditingController(text: widget.existing != null ? widget.existing!.price.toStringAsFixed(0) : '');
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      _modality = widget.existing!.modality;
      _subtype = widget.existing!.modalitySubtype;
    }
  }

  @override
  void dispose() {
    _priceController.dispose();
    super.dispose();
  }

  List<String> get _availableSubtypes {
    final all = modalitySubtypes[_modality] ?? const [];
    return all.where((s) => !widget.pricedKeys.contains('$_modality|$s') || s == widget.existing?.modalitySubtype).toList();
  }

  Future<void> _save() async {
    final price = double.tryParse(_priceController.text.trim());
    if (_modality == null || _subtype == null || price == null || price <= 0) {
      setState(() => _error = 'Please select a modality, subtype, and a valid price.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (widget.existing != null) {
        await widget.api.updatePricing(
          widget.existing!.id,
          modality: _modality!,
          modalitySubtype: _subtype!,
          price: price,
        );
      } else {
        await widget.api.addPricing(
          widget.centerId,
          modality: _modality!,
          modalitySubtype: _subtype!,
          price: price,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      setState(() => _error = 'Failed to save pricing.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing != null ? 'Edit Pricing' : 'Add Pricing'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _modality,
            decoration: const InputDecoration(labelText: 'Modality'),
            items: modalitySubtypes.keys
                .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                .toList(),
            onChanged: widget.existing != null
                ? null
                : (v) => setState(() {
                      _modality = v;
                      _subtype = null;
                    }),
          ),
          const SizedBox(height: AppTheme.gap),
          DropdownButtonFormField<String>(
            initialValue: _subtype,
            decoration: const InputDecoration(labelText: 'Subtype'),
            items: _availableSubtypes.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
            onChanged: _modality == null ? null : (v) => setState(() => _subtype = v),
          ),
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _priceController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Price (SDG)'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving...' : 'Save'),
        ),
      ],
    );
  }
}
