import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/center_room_api.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/models/user.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'shift_coverage_card.dart';

/// A center's "room" — its contracted radiologists plus temporary covering
/// members, the room lead, and a shared daily claim quota. Shared between
/// two audiences on the same screen: a center admin (own center or system
/// admin) can set the lead/quota; the room's lead radiologist (only) can
/// add/remove temporary coverage. Everyone with access can just view
/// membership.
class CenterRoomScreen extends ConsumerStatefulWidget {
  final String centerId;
  final String centerName;

  const CenterRoomScreen({
    super.key,
    required this.centerId,
    required this.centerName,
  });

  @override
  ConsumerState<CenterRoomScreen> createState() => _CenterRoomScreenState();
}

class _CenterRoomScreenState extends ConsumerState<CenterRoomScreen> {
  final _api = CenterRoomApi();
  final _radiologistApi = RadiologistApi();
  CenterRoom? _room;
  bool _loading = true;
  String? _error;
  bool _busy = false;
  bool _isRoomLead = false;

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
      final room = await _api.getRoom(widget.centerId);
      final role = ref.read(authProvider).user?.role;
      final isRoomLead =
          role == UserRole.radiologist &&
          (await _api.getMyLeadRooms()).any(
            (center) => center['id'] == widget.centerId,
          );
      if (!mounted) return;
      setState(() {
        _room = room;
        _isRoomLead = isRoomLead;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(
          e,
          fallback: AppLocalizations.of(context)!.centerRoom_loadError,
        );
        _loading = false;
      });
    }
  }

  bool get _isCenterAdmin {
    final role = ref.read(authProvider).user?.role;
    return role == UserRole.medicalCenterAdmin || role == UserRole.systemAdmin;
  }

  Future<void> _setLead(RoomMember member) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      await _api.setRoomLead(widget.centerId, member.radiologistId);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.centerRoom_leadSetSuccess)));
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, fallback: l10n.centerRoom_actionFailed),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setQuota() async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController();
    final quota = await showDialog<int?>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          l10n.centerRoom_setQuotaTitle,
          style: const TextStyle(color: AppColors.textPrimary),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.centerRoom_setQuotaMessage,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                labelText: l10n.centerRoom_quotaFieldLabel,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(null),
            child: Text(l10n.centerRoom_clearQuota),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.of(context).pop(int.tryParse(controller.text.trim())),
            child: Text(l10n.common_save),
          ),
        ],
      ),
    );
    if (!mounted) return;

    setState(() => _busy = true);
    try {
      await _api.setQuota(widget.centerId, quota);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.centerRoom_quotaSetSuccess)),
        );
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, fallback: l10n.centerRoom_actionFailed),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editWeekdays(RoomMember member) async {
    final l10n = AppLocalizations.of(context)!;
    final assignment = await showDialog<({Set<int> weekdays, int durationHours, int startHour, String modality})>(
      context: context,
      builder: (context) {
        var selectedModality = 'ALL';
        var selected = Set<int>.from(member.shiftFor(selectedModality).weekdays);
        var selectedHours = member.shiftFor(selectedModality).durationHours;
        var selectedStart = member.shiftFor(selectedModality).startHour;
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            backgroundColor: AppColors.surface,
            title: Text(
              l10n.centerRoom_scheduleTitle,
              style: const TextStyle(color: AppColors.textPrimary),
            ),
            content: SingleChildScrollView(child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.centerRoom_scanTypeLabel),
                DropdownButton<String>(
                  value: selectedModality,
                  isExpanded: true,
                  items: [
                    for (final type in const ['ALL', 'CT', 'MRI', 'XRAY', 'FLUOROSCOPY'])
                      DropdownMenuItem(
                        value: type,
                        child: Text(scanTypeLabel(l10n, type)),
                      ),
                  ],
                  onChanged: (value) => setDialogState(() {
                    selectedModality = value ?? selectedModality;
                    final shift = member.shiftFor(selectedModality);
                    selected = Set<int>.from(shift.weekdays);
                    selectedHours = shift.durationHours;
                    selectedStart = shift.startHour;
                  }),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  children: [
                    for (var weekday = 0; weekday < 7; weekday++)
                      FilterChip(
                        label: Text(weekdayShortName(context, weekday)),
                        selected: selected.contains(weekday),
                        onSelected: (checked) => setDialogState(() {
                          if (checked) {
                            selected.add(weekday);
                          } else {
                            selected.remove(weekday);
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(l10n.centerRoom_hoursPerDayLabel),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment(
                      value: 8,
                      label: Text(l10n.centerRoom_hours8),
                    ),
                    ButtonSegment(
                      value: 12,
                      label: Text(l10n.centerRoom_hours12),
                    ),
                    ButtonSegment(
                      value: 24,
                      label: Text(l10n.centerRoom_hours24),
                    ),
                  ],
                  selected: {selectedHours},
                  onSelectionChanged: (value) => setDialogState(
                    () => selectedHours = value.first,
                  ),
                ),
                const SizedBox(height: 16),
                Text(l10n.centerRoom_startHourLabel),
                const SizedBox(height: 4),
                DropdownButton<int>(
                  value: selectedStart,
                  isExpanded: true,
                  items: [
                    for (var hour = 0; hour < 24; hour++)
                      DropdownMenuItem(value: hour, child: Text(hourLabel(hour))),
                  ],
                  onChanged: (value) => setDialogState(
                    () => selectedStart = value ?? selectedStart,
                  ),
                ),
                Text(
                  selectedStart + selectedHours >= 24
                      ? l10n.centerRoom_shiftEndsAtNextDay(
                          hourLabel(selectedStart + selectedHours),
                        )
                      : l10n.centerRoom_shiftEndsAt(
                          hourLabel(selectedStart + selectedHours),
                        ),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            )),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.common_cancel),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop((
                  weekdays: selected,
                  durationHours: selectedHours,
                  startHour: selectedStart,
                  modality: selectedModality,
                )),
                child: Text(l10n.common_save),
              ),
            ],
          ),
        );
      },
    );
    if (assignment == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _api.setWeekdayAssignment(
        widget.centerId,
        member.radiologistId,
        assignment.weekdays.toList()..sort(),
        durationHours: assignment.durationHours,
        startHour: assignment.startHour,
        modality: assignment.modality,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.centerRoom_scheduleSetSuccess)),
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
                fallback: l10n.centerRoom_actionFailed,
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addCoverage() async {
    final l10n = AppLocalizations.of(context)!;
    final existingIds = (_room?.all ?? const [])
        .map((m) => m.radiologistId)
        .toSet();
    final results = await _radiologistApi.search();
    final candidates = results
        .where((r) => !existingIds.contains(r.id))
        .toList();
    if (!mounted) return;
    final picked = await showDialog<RadiologistSearchResult>(
      context: context,
      builder: (context) => SimpleDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          l10n.centerRoom_addCoverageTitle,
          style: const TextStyle(color: AppColors.textPrimary),
        ),
        children: candidates.isEmpty
            ? [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    l10n.centerRoom_noCandidates,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              ]
            : [
                for (final r in candidates)
                  SimpleDialogOption(
                    onPressed: () => Navigator.of(context).pop(r),
                    child: Text(
                      r.fullName,
                      style: const TextStyle(color: AppColors.textPrimary),
                    ),
                  ),
              ],
      ),
    );
    if (picked == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await _api.addCoverage(widget.centerId, picked.id);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.centerRoom_invitationSent)));
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, fallback: l10n.centerRoom_actionFailed),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeCoverage(RoomMember member) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      await _api.removeCoverage(widget.centerId, member.memberId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.centerRoom_coverageRemovedSuccess)),
        );
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, fallback: l10n.centerRoom_actionFailed),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.centerRoom_title(widget.centerName))),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(
        child: _loading
            ? const LoadingShimmerList()
            : _error != null
            ? ErrorView(message: _error!, onRetry: _load)
            : RefreshIndicator(
                onRefresh: () => withCacheBypass(_load),
                child: _buildBody(),
              ),
      ),
    );
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    final room = _room!;
    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        if (_isCenterAdmin)
          Padding(
            padding: const EdgeInsets.only(bottom: AppTheme.spacing),
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _setQuota,
              icon: const Icon(Icons.speed_outlined),
              label: Text(l10n.centerRoom_setQuotaButton),
            ),
          ),
        ShiftCoverageCard(
          coverageByModality: room.coverageByModality.isNotEmpty
              ? room.coverageByModality
              : {'ALL': room.coverage},
        ),
        Text(
          l10n.centerRoom_contractedTitle,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: AppTheme.gap),
        if (room.contracted.isEmpty)
          EmptyView(
            icon: Icons.people_outline_rounded,
            title: l10n.centerRoom_noContracted,
          )
        else
          for (final m in room.contracted) _memberCard(m, l10n),
        const SizedBox(height: AppTheme.spacing),
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.centerRoom_coveringTitle,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
            if (_isRoomLead)
              TextButton.icon(
                onPressed: _busy ? null : _addCoverage,
                icon: const Icon(Icons.person_add_outlined, size: 18),
                label: Text(l10n.centerRoom_addCoverageButton),
              ),
          ],
        ),
        const SizedBox(height: AppTheme.gap),
        if (room.covering.isEmpty)
          EmptyView(
            icon: Icons.person_off_outlined,
            title: l10n.centerRoom_noCovering,
          )
        else
          for (final m in room.covering) _memberCard(m, l10n),
      ],
    );
  }

  Widget _memberCard(RoomMember m, AppLocalizations l10n) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: AppColors.primary.withValues(alpha: 0.15),
            child: Text(
              m.fullName.isNotEmpty ? m.fullName[0].toUpperCase() : '?',
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    Text(
                      m.fullName,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (m.radiologistId == _room?.roomLeadRadiologistId)
                      Chip(
                        avatar: const Icon(Icons.star, size: 14),
                        label: Text(l10n.centerRoom_leadLabel),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                  ],
                ),
                Text(
                  m.email,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
                for (final shift in m.shifts.where((shift) => shift.weekdays.isNotEmpty))
                  Text(
                    '${shift.modality == 'ALL' ? '' : '${scanTypeLabel(l10n, shift.modality)} · '}${shift.weekdays.map((day) => weekdayShortName(context, day)).join(', ')} · ${l10n.centerRoom_shiftRange(hourLabel(shift.startHour), hourLabel(shift.startHour + shift.durationHours))} (${l10n.centerRoom_hoursPerDay(shift.durationHours)})',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
          if (_isRoomLead)
            IconButton(
              tooltip: l10n.centerRoom_setScheduleButton,
              onPressed: _busy ? null : () => _editWeekdays(m),
              icon: const Icon(Icons.calendar_month_outlined, size: 20),
            ),
          if (_isCenterAdmin && !m.isCoverage)
            TextButton(
              onPressed: _busy ? null : () => _setLead(m),
              child: Text(
                l10n.centerRoom_makeLeadButton,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          if (_isRoomLead && m.isCoverage)
            IconButton(
              tooltip: l10n.centerRoom_removeCoverageButton,
              onPressed: _busy ? null : () => _removeCoverage(m),
              icon: const Icon(
                Icons.remove_circle_outline,
                color: AppColors.danger,
                size: 20,
              ),
            ),
        ],
      ),
    );
  }
}
