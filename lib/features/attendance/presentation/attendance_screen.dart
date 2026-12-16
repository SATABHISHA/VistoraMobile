import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:vistora_mobile/app/theme/app_theme.dart';
import 'package:vistora_mobile/core/widgets/async_state_view.dart';
import 'package:vistora_mobile/core/widgets/responsive_center.dart';
import 'package:vistora_mobile/core/widgets/status_badge.dart';
import 'package:vistora_mobile/features/attendance/domain/attendance_models.dart';
import 'package:vistora_mobile/features/attendance/presentation/attendance_providers.dart';
import 'package:vistora_mobile/features/attendance/presentation/team_attendance_screen.dart';
import 'package:vistora_mobile/features/auth/presentation/auth_controller.dart';

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen>
    with WidgetsBindingObserver {
  late DateTime _month;
  late DateTime _activeDay;
  Timer? _dayRolloverTimer;
  bool _punching = false;
  bool _workTypePromptOpen = false;
  bool _lateSubmitting = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _activeDay = DateTime(now.year, now.month, now.day);
    WidgetsBinding.instance.addObserver(this);
    _scheduleDayRollover();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    _refreshAttendanceForCurrentDay();
    _scheduleDayRollover();
  }

  void _refreshAttendanceForCurrentDay() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (today != _activeDay) {
      final wasShowingCurrentMonth =
          _month.year == _activeDay.year && _month.month == _activeDay.month;
      setState(() {
        _activeDay = today;
        if (wasShowingCurrentMonth) {
          _month = DateTime(today.year, today.month);
        }
      });
    }
    ref.invalidate(todayAttendanceProvider);
    ref.invalidate(
      attendanceCalendarProvider(AttendanceMonth(_month.year, _month.month)),
    );
  }

  void _scheduleDayRollover() {
    _dayRolloverTimer?.cancel();
    final now = DateTime.now();
    final nextDay = DateTime(now.year, now.month, now.day + 1);
    _dayRolloverTimer = Timer(
      nextDay.difference(now) + const Duration(seconds: 1),
      () {
        if (!mounted) return;
        _refreshAttendanceForCurrentDay();
        _scheduleDayRollover();
      },
    );
  }

  Future<void> _refresh() async {
    ref.invalidate(todayAttendanceProvider);
    ref.invalidate(lateAttendanceRequestsProvider);
    ref.invalidate(
      attendanceCalendarProvider(AttendanceMonth(_month.year, _month.month)),
    );
    await ref.read(todayAttendanceProvider.future);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dayRolloverTimer?.cancel();
    super.dispose();
  }

  Future<void> _punch(TodayAttendance today) async {
    final clockIn = today.canClockIn;
    final action = clockIn ? 'clock in' : 'clock out';
    final geofenceDisclosure = today.geofence.enabled
        ? ' The location will also be checked against your company geofence.'
        : '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Confirm ${clockIn ? 'Clock In' : 'Clock Out'}'),
        content: Text(
          'Vistora will capture your precise current location only for this attendance punch. Your device’s built-in address service may use the coordinates to resolve an address. Coordinates and any resolved address will be sent to Vistora, saved with the record, and visible to your tenant HR/Admin and, where applicable, your supervisor. No background location tracking is used.$geofenceDisclosure',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(clockIn ? 'Clock In' : 'Clock Out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _punching = true);
    try {
      final location = await ref
          .read(locationServiceProvider)
          .currentAttendanceLocation();
      final updated = await ref
          .read(attendanceRepositoryProvider)
          .punch(
            clockIn: clockIn,
            latitude: location.latitude,
            longitude: location.longitude,
            locationAddress: location.address,
            accuracyMeters: location.accuracyMeters,
          );
      if (clockIn && updated.workTypeRequired && mounted) {
        await _showRequiredWorkType(updated);
      }
      ref.invalidate(todayAttendanceProvider);
      ref.invalidate(lateAttendanceRequestsProvider);
      ref.invalidate(
        attendanceCalendarProvider(AttendanceMonth(_month.year, _month.month)),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Attendance $action recorded successfully.')),
        );
      }
    } catch (error) {
      if (error.toString().toLowerCase().contains('work type')) {
        ref.invalidate(todayAttendanceProvider);
        try {
          final fresh = await ref.read(todayAttendanceProvider.future);
          if (fresh.workTypeRequired && mounted) {
            await _showRequiredWorkType(fresh);
          }
        } catch (_) {}
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _punching = false);
    }
  }

  Future<void> _showRequiredWorkType(
    TodayAttendance value, {
    bool mandatory = true,
  }) async {
    if (!mounted) return;
    if (!value.attendanceWorkTypesEnabled) {
      if (!mandatory) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Work type selection is disabled by your HR/Admin.'),
          ),
        );
      }
      return;
    }
    if (value.attendanceWorkTypes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No active work types are configured. Ask your HR/Admin to add one.',
          ),
        ),
      );
      return;
    }
    if (_workTypePromptOpen) return;
    _workTypePromptOpen = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: !mandatory,
        builder: (_) => _RequiredWorkTypeDialog(
          types: value.attendanceWorkTypes,
          mandatory: mandatory,
          currentTypeId: value.attendance?.workTypeId,
          onConfirm: (typeId) async {
            try {
              await ref.read(attendanceRepositoryProvider).setWorkType(typeId);
              ref.invalidate(todayAttendanceProvider);
              return null;
            } catch (error) {
              return error.toString();
            }
          },
        ),
      );
    } finally {
      _workTypePromptOpen = false;
    }
  }

  Future<void> _forgotAttendance(TodayAttendance today) async {
    if (!today.previousAttendanceEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Previous-day attendance is disabled by your HR/Admin.',
          ),
        ),
      );
      return;
    }
    final form = await showDialog<_LateAttendanceForm>(
      context: context,
      builder: (_) => _ForgotAttendanceDialog(
        workTypes: today.attendanceWorkTypes,
        workTypeRequired: today.attendanceWorkTypesEnabled,
      ),
    );
    if (form == null || !mounted) return;
    setState(() => _lateSubmitting = true);
    try {
      final location = await ref
          .read(locationServiceProvider)
          .currentAttendanceLocation();
      await ref
          .read(attendanceRepositoryProvider)
          .submitLateAttendance(
            date: form.date,
            checkInTime: form.checkIn,
            checkOutTime: form.checkOut,
            latitude: location.latitude,
            longitude: location.longitude,
            reason: form.reason,
            workTypeId: form.workTypeId,
          );
      ref.invalidate(lateAttendanceRequestsProvider);
      ref.invalidate(todayAttendanceProvider);
      ref.invalidate(
        attendanceCalendarProvider(
          AttendanceMonth(form.date.year, form.date.month),
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              today.lateAttendanceAutoApprove
                  ? 'Previous-day attendance recorded and approved.'
                  : 'Previous-day attendance sent for approval.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _lateSubmitting = false);
    }
  }

  Future<void> _reviewLateAttendance(
    LateAttendanceRequest item, {
    required bool approve,
  }) async {
    String? notes;
    if (approve) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Approve previous-day attendance?'),
          content: Text(
            '${item.employeeName} · ${DateFormat.yMMMd().format(item.attendanceDate)} will be added to the attendance register.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Approve'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    } else {
      notes = await showDialog<String>(
        context: context,
        builder: (_) => const _AttendanceRejectRemarkDialog(),
      );
      if (notes == null) return;
    }
    try {
      await ref
          .read(attendanceRepositoryProvider)
          .reviewLateAttendance(
            requestId: item.id,
            approve: approve,
            reviewNotes: notes,
          );
      ref.invalidate(pendingLateAttendanceRequestsProvider);
      ref.invalidate(lateAttendanceRequestsProvider);
      ref.invalidate(todayAttendanceProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              approve ? 'Attendance approved.' : 'Attendance rejected.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> _regularize(AttendanceDay day) async {
    if (day.id == null) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => const _RegularizationDialog(),
    );
    if (reason == null || !mounted) return;
    try {
      await ref
          .read(attendanceRepositoryProvider)
          .regularize(attendanceId: day.id!, reason: reason);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Regularization request submitted.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authControllerProvider).session;
    final role = session?.user.normalizedRole;
    if (const {'admin', 'hr', 'superadmin'}.contains(role)) {
      return const TeamAttendanceScreen();
    }
    final today = ref.watch(todayAttendanceProvider);
    final period = AttendanceMonth(_month.year, _month.month);
    final calendar = ref.watch(attendanceCalendarProvider(period));
    return Scaffold(
      appBar: AppBar(title: const Text('My Attendance')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ResponsiveCenter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              today.when(
                loading: () => const Card(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
                error: (error, _) => AsyncErrorCard(
                  error: error,
                  onRetry: () => ref.invalidate(todayAttendanceProvider),
                ),
                data: (value) {
                  if (value.workTypeRequired && !_workTypePromptOpen) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _showRequiredWorkType(value);
                    });
                  }
                  return Column(
                    children: [
                      _TodayCard(
                        value: value,
                        busy: _punching,
                        onPunch: value.canClockIn || value.canClockOut
                            ? () => _punch(value)
                            : null,
                        onForgotAttendance: value.previousAttendanceEnabled
                            ? () => _forgotAttendance(value)
                            : null,
                        onEditWorkType:
                            value.attendanceWorkTypesEnabled &&
                                value.attendance?.checkInAt != null
                            ? () =>
                                  _showRequiredWorkType(value, mandatory: false)
                            : null,
                        lateSubmitting: _lateSubmitting,
                      ),
                      if (value.previousAttendanceEnabled) ...[
                        const SizedBox(height: 10),
                        ref
                            .watch(lateAttendanceRequestsProvider)
                            .when(
                              loading: () => const LinearProgressIndicator(),
                              error: (error, _) =>
                                  Text('Could not load requests: $error'),
                              data: (items) => _MyLateRequests(
                                items: role == 'supervisor'
                                    ? items
                                          .where(
                                            (item) =>
                                                item.employeeId ==
                                                session?.employeeId,
                                          )
                                          .toList()
                                    : items,
                              ),
                            ),
                        if (role == 'supervisor') ...[
                          const SizedBox(height: 10),
                          ref
                              .watch(pendingLateAttendanceRequestsProvider)
                              .when(
                                loading: () => const LinearProgressIndicator(),
                                error: (error, _) => Text(
                                  'Could not load team requests: $error',
                                ),
                                data: (items) {
                                  final teamItems = items
                                      .where(
                                        (item) =>
                                            item.employeeId !=
                                            session?.employeeId,
                                      )
                                      .toList();
                                  return teamItems.isEmpty
                                      ? const SizedBox.shrink()
                                      : _SupervisorLateAttendancePanel(
                                          items: teamItems,
                                          onApprove: (item) =>
                                              _reviewLateAttendance(
                                                item,
                                                approve: true,
                                              ),
                                          onReject: (item) =>
                                              _reviewLateAttendance(
                                                item,
                                                approve: false,
                                              ),
                                        );
                                },
                              ),
                        ],
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
              _MonthHeader(
                month: _month,
                onPrevious: () => setState(
                  () => _month = DateTime(_month.year, _month.month - 1),
                ),
                onNext: () => setState(
                  () => _month = DateTime(_month.year, _month.month + 1),
                ),
              ),
              const SizedBox(height: 12),
              calendar.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(),
                  ),
                ),
                error: (error, _) => AsyncErrorCard(
                  error: error,
                  onRetry: () =>
                      ref.invalidate(attendanceCalendarProvider(period)),
                ),
                data: (value) =>
                    _Calendar(value: value, onRegularize: _regularize),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RegularizationDialog extends StatefulWidget {
  const _RegularizationDialog();

  @override
  State<_RegularizationDialog> createState() => _RegularizationDialogState();
}

class _RegularizationDialogState extends State<_RegularizationDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isNotEmpty) Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Request regularization'),
      content: TextField(
        controller: _controller,
        minLines: 3,
        maxLines: 5,
        maxLength: 500,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: const InputDecoration(
          labelText: 'Reason',
          hintText: 'Explain what needs to be corrected',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Submit')),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.value,
    required this.busy,
    this.onPunch,
    this.onForgotAttendance,
    this.onEditWorkType,
    this.lateSubmitting = false,
  });

  final TodayAttendance value;
  final bool busy;
  final VoidCallback? onPunch;
  final VoidCallback? onForgotAttendance;
  final VoidCallback? onEditWorkType;
  final bool lateSubmitting;

  @override
  Widget build(BuildContext context) {
    final record = value.attendance;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Wrap(
          spacing: 20,
          runSpacing: 20,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            SizedBox(
              width: 500,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "TODAY'S ATTENDANCE",
                    style: TextStyle(
                      color: VistoraColors.muted,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    record == null
                        ? 'Not clocked in'
                        : record.checkOutAt == null
                        ? 'Working now'
                        : 'Day completed',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'In ${_time(record?.checkInAt)}  •  Out ${_time(record?.checkOutAt)}${value.canViewWorkedHours ? '  •  Worked ${_duration(record?.workedMinutes ?? 0)}' : ''}',
                  ),
                  if (record?.workType != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: VistoraColors.cyan.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(
                          color: VistoraColors.cyan.withValues(alpha: .35),
                        ),
                      ),
                      child: Text(
                        '🧭 Type of work: ${record!.workType}',
                        style: const TextStyle(
                          color: VistoraColors.cyan,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.my_location_outlined,
                        size: 17,
                        color: VistoraColors.cyan,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          value.geofence.enabled
                              ? 'Location captured; office boundary enforced'
                              : 'Location captured; office boundary not enforced',
                          style: const TextStyle(
                            color: VistoraColors.cyan,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed: busy ? null : onPunch,
              icon: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      value.canClockOut
                          ? Icons.logout_outlined
                          : Icons.login_outlined,
                    ),
              label: Text(
                value.canClockIn
                    ? 'Clock In'
                    : value.canClockOut
                    ? 'Clock Out'
                    : 'Attendance Recorded',
              ),
            ),
            if (onForgotAttendance != null)
              OutlinedButton.icon(
                onPressed: lateSubmitting ? null : onForgotAttendance,
                icon: lateSubmitting
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.event_available_outlined),
                label: const Text('Forgot attendance?'),
              ),
            if (onEditWorkType != null)
              OutlinedButton.icon(
                onPressed: busy ? null : onEditWorkType,
                icon: const Icon(Icons.edit_calendar_outlined),
                label: Text(
                  record?.workType == null
                      ? "Select today's work type"
                      : "Change today's work type",
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _time(DateTime? time) =>
      time == null ? '—' : DateFormat.jm().format(time);
  static String _duration(int minutes) =>
      '${minutes ~/ 60}h ${minutes.remainder(60)}m';
}

class _RequiredWorkTypeDialog extends StatefulWidget {
  const _RequiredWorkTypeDialog({
    required this.types,
    required this.onConfirm,
    required this.mandatory,
    this.currentTypeId,
  });
  final List<AttendanceWorkTypeOption> types;
  final Future<String?> Function(int id) onConfirm;
  final bool mandatory;
  final int? currentTypeId;

  @override
  State<_RequiredWorkTypeDialog> createState() =>
      _RequiredWorkTypeDialogState();
}

class _RequiredWorkTypeDialogState extends State<_RequiredWorkTypeDialog> {
  int? _selectedId;
  bool _saving = false;
  bool _allowPop = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final currentTypeId = widget.currentTypeId;
    _selectedId = widget.types.any((type) => type.id == currentTypeId)
        ? currentTypeId
        : null;
  }

  Future<void> _confirm() async {
    final id = _selectedId;
    if (id == null || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onConfirm(id);
    if (!mounted) return;
    if (error == null) {
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _allowPop || !widget.mandatory,
    child: Dialog(
      insetPadding: const EdgeInsets.all(18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 700),
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1A2542), Color(0xFF11162A), Color(0xFF251833)],
          ),
          border: Border.all(color: VistoraColors.cyan.withValues(alpha: .4)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.check_circle_outline,
                color: VistoraColors.cyan,
                size: 36,
              ),
              const SizedBox(height: 8),
              Text(
                widget.mandatory
                    ? 'CHECK-IN COMPLETE'
                    : "UPDATE TODAY'S WORK TYPE",
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: VistoraColors.cyan,
                  fontSize: 11,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.mandatory
                    ? 'What are you working on today?'
                    : "Select or correct today's work type",
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.mandatory
                    ? 'Choose one work type to complete your check-in. This required screen cannot be dismissed.'
                    : 'You can update the work type saved for today. The attendance record will reflect the change.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: VistoraColors.muted,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 18),
              for (var i = 0; i < widget.types.length; i++) ...[
                TweenAnimationBuilder<double>(
                  duration: Duration(milliseconds: 280 + i * 60),
                  tween: Tween(begin: 0, end: 1),
                  builder: (context, value, child) => Opacity(
                    opacity: value,
                    child: Transform.translate(
                      offset: Offset(0, 10 * (1 - value)),
                      child: child,
                    ),
                  ),
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    color: _selectedId == widget.types[i].id
                        ? VistoraColors.cyan.withValues(alpha: .12)
                        : null,
                    child: InkWell(
                      onTap: _saving
                          ? null
                          : () => setState(() {
                              _selectedId = widget.types[i].id;
                              _error = null;
                            }),
                      child: Padding(
                        padding: const EdgeInsets.all(15),
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: VistoraColors.cyan.withValues(
                                alpha: .12,
                              ),
                              child: Icon(
                                [
                                  Icons.explore_outlined,
                                  Icons.business_center_outlined,
                                  Icons.groups_2_outlined,
                                  Icons.medical_services_outlined,
                                  Icons.work_outline,
                                ][i % 5],
                                color: VistoraColors.cyan,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                widget.types[i].name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            Icon(
                              _selectedId == widget.types[i].id
                                  ? Icons.check_circle
                                  : Icons.circle_outlined,
                              color: VistoraColors.cyan,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(color: VistoraColors.pink),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (!widget.mandatory)
                    OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  FilledButton.icon(
                    onPressed: _selectedId == null || _saving ? null : _confirm,
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_circle_outline),
                    label: Text(
                      _saving
                          ? 'Saving?'
                          : widget.mandatory
                          ? 'OK, finish check-in'
                          : 'Save work type',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _LateAttendanceForm {
  const _LateAttendanceForm({
    required this.date,
    required this.checkIn,
    this.checkOut,
    this.reason,
    this.workTypeId,
  });
  final DateTime date;
  final String checkIn;
  final String? checkOut;
  final String? reason;
  final int? workTypeId;
}

class _ForgotAttendanceDialog extends StatefulWidget {
  const _ForgotAttendanceDialog({
    required this.workTypes,
    required this.workTypeRequired,
  });
  final List<AttendanceWorkTypeOption> workTypes;
  final bool workTypeRequired;

  @override
  State<_ForgotAttendanceDialog> createState() =>
      _ForgotAttendanceDialogState();
}

class _ForgotAttendanceDialogState extends State<_ForgotAttendanceDialog> {
  late DateTime _date;
  final _checkIn = TextEditingController(text: '09:00');
  final _checkOut = TextEditingController();
  final _reason = TextEditingController();
  int? _workTypeId;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _date = DateTime(now.year, now.month, now.day - 1);
    _workTypeId = null;
  }

  @override
  void dispose() {
    _checkIn.dispose();
    _checkOut.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final selected = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: yesterday,
    );
    if (selected != null) setState(() => _date = selected);
  }

  void _submit() {
    final timePattern = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
    if (!timePattern.hasMatch(_checkIn.text.trim())) {
      setState(
        () => _error = 'Enter check-in time in 24-hour format, such as 09:00.',
      );
      return;
    }
    final out = _checkOut.text.trim();
    if (out.isNotEmpty && !timePattern.hasMatch(out)) {
      setState(
        () => _error = 'Enter check-out time in 24-hour format, such as 18:00.',
      );
      return;
    }
    if (widget.workTypeRequired && _workTypeId == null) {
      setState(() => _error = 'Select the type of work for this attendance.');
      return;
    }
    if (out.isNotEmpty && _minutes(out) <= _minutes(_checkIn.text.trim())) {
      setState(
        () => _error =
            'Check-out must be later than check-in on the selected date.',
      );
      return;
    }
    Navigator.pop(
      context,
      _LateAttendanceForm(
        date: _date,
        checkIn: _checkIn.text.trim(),
        checkOut: out.isEmpty ? null : out,
        reason: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
        workTypeId: _workTypeId,
      ),
    );
  }

  static int _minutes(String value) {
    final parts = value.split(':');
    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Submit missed attendance'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Your current location will be saved. A supervisor or tenant HR/Admin may need to approve the request.',
          style: TextStyle(color: VistoraColors.muted, fontSize: 12),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _pickDate,
          icon: const Icon(Icons.calendar_month_outlined),
          label: Text(DateFormat.yMMMMd().format(_date)),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _checkIn,
          keyboardType: TextInputType.datetime,
          decoration: const InputDecoration(
            labelText: 'Check-in time (24-hour)',
            hintText: '09:00',
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _checkOut,
          keyboardType: TextInputType.datetime,
          decoration: const InputDecoration(
            labelText: 'Check-out time (optional)',
            hintText: '18:00',
          ),
        ),
        if (widget.workTypeRequired) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            value: _workTypeId,
            decoration: const InputDecoration(labelText: 'Type of work'),
            items: widget.workTypes
                .map(
                  (item) =>
                      DropdownMenuItem(value: item.id, child: Text(item.name)),
                )
                .toList(),
            onChanged: (value) => setState(() => _workTypeId = value),
          ),
        ],
        const SizedBox(height: 8),
        TextField(
          controller: _reason,
          maxLength: 500,
          minLines: 2,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Reason (optional)'),
        ),
        if (_error != null)
          Text(_error!, style: const TextStyle(color: VistoraColors.pink)),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton.icon(
        onPressed: _submit,
        icon: const Icon(Icons.send_outlined),
        label: const Text('Submit'),
      ),
    ],
  );
}

class _SupervisorLateAttendancePanel extends StatelessWidget {
  const _SupervisorLateAttendancePanel({
    required this.items,
    required this.onApprove,
    required this.onReject,
  });
  final List<LateAttendanceRequest> items;
  final ValueChanged<LateAttendanceRequest> onApprove;
  final ValueChanged<LateAttendanceRequest> onReject;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.fact_check_outlined, color: VistoraColors.amber),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Team attendance requests',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
              Text(
                '${items.length} pending',
                style: const TextStyle(
                  color: VistoraColors.amber,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final item in items)
            Container(
              margin: const EdgeInsets.only(top: 7),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: VistoraColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: VistoraColors.amber.withValues(alpha: .22),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    item.employeeName,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${item.employeeCode} · ${DateFormat.yMMMd().format(item.attendanceDate)} · In ${item.checkInAt == null ? '—' : DateFormat.jm().format(item.checkInAt!.toLocal())}',
                    style: const TextStyle(
                      color: VistoraColors.muted,
                      fontSize: 12,
                    ),
                  ),
                  if (item.workType != null)
                    Text(
                      'Type of work: ${item.workType}',
                      style: const TextStyle(
                        color: VistoraColors.cyan,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  if (item.reason != null)
                    Text(
                      'Reason: ${item.reason}',
                      style: const TextStyle(
                        color: VistoraColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton.tonal(
                        onPressed: () => onApprove(item),
                        child: const Text('Approve'),
                      ),
                      OutlinedButton(
                        onPressed: () => onReject(item),
                        child: const Text('Reject'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _AttendanceRejectRemarkDialog extends StatefulWidget {
  const _AttendanceRejectRemarkDialog();
  @override
  State<_AttendanceRejectRemarkDialog> createState() =>
      _AttendanceRejectRemarkDialogState();
}

class _AttendanceRejectRemarkDialogState
    extends State<_AttendanceRejectRemarkDialog> {
  final _controller = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Reject attendance request'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('A reason is required and will be visible to the employee.'),
        const SizedBox(height: 10),
        TextField(
          controller: _controller,
          minLines: 3,
          maxLines: 5,
          maxLength: 2000,
          decoration: const InputDecoration(labelText: 'Reason for rejection'),
        ),
        if (_error != null)
          Text(_error!, style: const TextStyle(color: VistoraColors.pink)),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (_controller.text.trim().isEmpty) {
            setState(() => _error = 'Enter a reason before rejecting.');
            return;
          }
          Navigator.pop(context, _controller.text.trim());
        },
        child: const Text('Reject'),
      ),
    ],
  );
}

class _MyLateRequests extends StatelessWidget {
  const _MyLateRequests({required this.items});
  final List<LateAttendanceRequest> items;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Previous-day attendance requests',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            const Text(
              'No requests submitted yet.',
              style: TextStyle(color: VistoraColors.muted),
            )
          else
            for (final item in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${DateFormat.yMMMd().format(item.attendanceDate)} · ${item.workType ?? 'Attendance'}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    StatusBadge(item.status),
                  ],
                ),
              ),
        ],
      ),
    ),
  );
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader({
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });
  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          DateFormat.yMMMM().format(month),
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
        ),
      ),
      IconButton(
        tooltip: 'Previous month',
        onPressed: onPrevious,
        icon: const Icon(Icons.chevron_left),
      ),
      IconButton(
        tooltip: 'Next month',
        onPressed: onNext,
        icon: const Icon(Icons.chevron_right),
      ),
    ],
  );
}

class _Calendar extends StatelessWidget {
  const _Calendar({required this.value, required this.onRegularize});
  final AttendanceCalendar value;
  final ValueChanged<AttendanceDay> onRegularize;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: value.summary.entries
              .where((entry) => entry.value > 0)
              .map((entry) => StatusBadge('${entry.key}: ${entry.value}'))
              .toList(),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 720 ? 7 : 2;
            final cardWidth =
                (constraints.maxWidth - ((columns - 1) * 8)) / columns;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: value.days.map((day) {
                final hasTiming =
                    day.checkInAt != null ||
                    day.checkOutAt != null ||
                    day.workedMinutes > 0;
                return SizedBox(
                  width: cardWidth,
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: day.id == null ? null : () => onRegularize(day),
                      child: Padding(
                        padding: const EdgeInsets.all(11),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${day.day}  ${day.weekday}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 16),
                            StatusBadge(day.status ?? 'upcoming'),
                            if (day.holidayName != null ||
                                day.leaveName != null) ...[
                              const SizedBox(height: 5),
                              Text(
                                day.holidayName ?? day.leaveName!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10),
                              ),
                            ],
                            if (hasTiming) ...[
                              const SizedBox(height: 8),
                              TweenAnimationBuilder<double>(
                                duration: const Duration(milliseconds: 420),
                                curve: Curves.easeOutCubic,
                                tween: Tween(begin: 0, end: 1),
                                builder: (context, value, child) => Opacity(
                                  opacity: value,
                                  child: Transform.translate(
                                    offset: Offset(0, 8 * (1 - value)),
                                    child: child,
                                  ),
                                ),
                                child: _DayTiming(day: day),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

class _DayTiming extends StatelessWidget {
  const _DayTiming({required this.day});

  final AttendanceDay day;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
    decoration: BoxDecoration(
      color: VistoraColors.cyan.withValues(alpha: .07),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: VistoraColors.cyan.withValues(alpha: .2)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TimingRow(
          icon: Icons.login_outlined,
          label: 'In',
          value: _time(day.checkInAt),
        ),
        const SizedBox(height: 3),
        _TimingRow(
          icon: Icons.logout_outlined,
          label: 'Out',
          value: _time(day.checkOutAt),
        ),
        if (day.workType != null) ...[
          const SizedBox(height: 4),
          Text(
            '🧭 ${day.workType}',
            style: const TextStyle(
              color: VistoraColors.cyan,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
        if (day.isLateEntry) ...[
          const SizedBox(height: 4),
          const Text(
            'Added later',
            style: TextStyle(
              color: VistoraColors.amber,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
        if (day.canViewWorkedHours) ...[
          const SizedBox(height: 4),
          Text(
            'Total ${_duration(day.workedMinutes)}',
            style: const TextStyle(
              color: VistoraColors.green,
              fontSize: 11,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ],
    ),
  );

  static String _time(DateTime? value) =>
      value == null ? '—' : DateFormat.jm().format(value.toLocal());

  static String _duration(int minutes) =>
      '${minutes ~/ 60}h ${minutes.remainder(60)}m';
}

class _TimingRow extends StatelessWidget {
  const _TimingRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 13, color: VistoraColors.cyan),
      const SizedBox(width: 4),
      Text(
        '$label ',
        style: const TextStyle(
          color: VistoraColors.muted,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
      Expanded(
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900),
        ),
      ),
    ],
  );
}
