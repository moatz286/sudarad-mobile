import 'package:flutter/material.dart';
import '../../../core/api/centers_api.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/constants/modality_subtypes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Center-admin: view/add/edit the prices the center charges per
/// modality/subtype ([CenterPricingItem]); new/edited prices need platform
/// approval before taking effect.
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
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.centerPricing_loadError);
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
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.common_pricing),
        actions: [
          if (!_loading && _error == null && _center?.isVerified == true)
            IconButton(
              onPressed: _openAddDialog,
              icon: const Icon(Icons.add),
            ),
        ],
      ),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _buildBody()),
    );
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    final center = _center!;
    if (!center.isVerified) {
      return EmptyView(
        icon: Icons.verified_outlined,
        title: l10n.common_verificationRequired,
        subtitle: l10n.centerPricing_verificationRequiredMessage,
      );
    }
    final pricing = _pricing ?? [];
    if (pricing.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => withCacheBypass(_load),
        child: ListView(
          children: [
            const SizedBox(height: 80),
            EmptyView(
              icon: Icons.sell_outlined,
              title: l10n.centerPricing_emptyTitle,
              subtitle: l10n.centerPricing_emptySubtitle,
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
      onRefresh: () => withCacheBypass(_load),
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
                            Text(formatCurrency(context, item.price),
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
                          item.isApproved ? l10n.centerPricing_approvedLabel : l10n.common_pending,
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
    final l10n = AppLocalizations.of(context)!;
    final price = double.tryParse(_priceController.text.trim());
    if (_modality == null || _subtype == null || price == null || price <= 0) {
      setState(() => _error = l10n.centerPricing_validationError);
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
      setState(() => _error = l10n.centerPricing_saveError);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(widget.existing != null ? l10n.centerPricing_editDialogTitle : l10n.centerPricing_addDialogTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _modality,
            decoration: InputDecoration(labelText: l10n.centerPricing_modalityFieldLabel),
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
            decoration: InputDecoration(labelText: l10n.centerPricing_subtypeFieldLabel),
            items: _availableSubtypes.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
            onChanged: _modality == null ? null : (v) => setState(() => _subtype = v),
          ),
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _priceController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: l10n.centerPricing_priceFieldLabel),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.common_cancel)),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? l10n.common_saving : l10n.common_save),
        ),
      ],
    );
  }
}
