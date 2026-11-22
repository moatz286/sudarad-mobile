import 'package:flutter/material.dart';
import '../../../core/widgets/confirm_action.dart';

import '../../../core/api/center_room_api.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';

class RadiologistInvitationsScreen extends StatefulWidget {
  const RadiologistInvitationsScreen({super.key});

  @override
  State<RadiologistInvitationsScreen> createState() =>
      _RadiologistInvitationsScreenState();
}

class _RadiologistInvitationsScreenState
    extends State<RadiologistInvitationsScreen> {
  final _radiologistApi = RadiologistApi();
  final _roomApi = CenterRoomApi();
  List<ContractInvitation> _contracts = [];
  List<Map<String, dynamic>> _coverage = [];
  bool _loading = true;
  String? _error;
  String? _busyId;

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
      final results = await Future.wait([
        _radiologistApi.myContractInvitations(),
        _roomApi.getMyCoverageInvitations(),
      ]);
      if (!mounted) return;
      setState(() {
        _contracts = results[0] as List<ContractInvitation>;
        _coverage = results[1] as List<Map<String, dynamic>>;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(
          error,
          fallback: AppLocalizations.of(context)!.invitations_loadError,
        );
        _loading = false;
      });
    }
  }

  Future<void> _respond(
    String id, {
    required bool contract,
    required bool accept,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await confirmAction(
      context,
      title: accept ? l10n.confirm_acceptInvitationTitle : l10n.confirm_declineInvitationTitle,
      message: accept ? l10n.confirm_acceptInvitationBody : l10n.confirm_declineInvitationBody,
      confirmLabel: accept ? l10n.confirm_acceptInvitationAction : l10n.confirm_declineInvitationAction,
      destructive: !accept,
    );
    if (!ok || !mounted) return;
    setState(() => _busyId = id);
    try {
      if (contract) {
        await _radiologistApi.respondToContractInvitation(id, accept: accept);
      } else if (accept) {
        await _roomApi.acceptCoverageInvitation(id);
      } else {
        await _roomApi.rejectCoverageInvitation(id);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              accept ? l10n.invitations_accepted : l10n.invitations_rejected,
            ),
          ),
        );
      }
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                error,
                fallback: l10n.invitations_actionFailed,
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.invitations_title)),
      body: SafeArea(
        child: _loading
            ? const LoadingShimmerList()
            : _error != null
            ? ErrorView(message: _error!, onRetry: _load)
            : RefreshIndicator(
                onRefresh: () => withCacheBypass(_load),
                child: _buildList(l10n),
              ),
      ),
    );
  }

  Widget _buildList(AppLocalizations l10n) {
    if (_contracts.isEmpty && _coverage.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 100),
          EmptyView(
            icon: Icons.mark_email_read_outlined,
            title: l10n.invitations_empty,
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        if (_contracts.isNotEmpty) ...[
          _sectionTitle(l10n.invitations_contracts),
          for (final invitation in _contracts)
            _invitationCard(
              id: invitation.id,
              title: invitation.centerName,
              detail: [
                invitation.centerCity,
                invitation.centerAddress,
              ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
              kind: l10n.invitations_contractType,
              l10n: l10n,
              onAccept: () =>
                  _respond(invitation.id, contract: true, accept: true),
              onReject: () =>
                  _respond(invitation.id, contract: true, accept: false),
            ),
        ],
        if (_coverage.isNotEmpty) ...[
          _sectionTitle(l10n.invitations_coverage),
          for (final invitation in _coverage)
            _invitationCard(
              id: invitation['id'] as String,
              title:
                  (invitation['center'] as Map<String, dynamic>?)?['name']
                      as String? ??
                  '',
              detail: [
                (invitation['center'] as Map<String, dynamic>?)?['city']
                    as String?,
                (invitation['center'] as Map<String, dynamic>?)?['address']
                    as String?,
              ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
              kind: l10n.invitations_coverageType,
              l10n: l10n,
              onAccept: () => _respond(
                invitation['id'] as String,
                contract: false,
                accept: true,
              ),
              onReject: () => _respond(
                invitation['id'] as String,
                contract: false,
                accept: false,
              ),
            ),
        ],
      ],
    );
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 10),
    child: Text(
      title,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _invitationCard({
    required String id,
    required String title,
    required String detail,
    required String kind,
    required AppLocalizations l10n,
    required VoidCallback onAccept,
    required VoidCallback onReject,
  }) {
    final busy = _busyId == id;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            kind,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              detail,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: busy ? null : onReject,
                child: Text(l10n.invitations_reject),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: busy ? null : onAccept,
                icon: busy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_rounded, size: 17),
                label: Text(l10n.invitations_accept),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
