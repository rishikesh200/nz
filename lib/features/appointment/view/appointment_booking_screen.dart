import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/core/providers/session_provider.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/appointment/providers/saloon_booking_api_provider.dart';
import 'package:nyufaz/features/cart/models/booked_slot.dart';
import 'package:nyufaz/features/cart/providers/cart_provider.dart';
import 'package:nyufaz/features/treatments/models/treatment_model.dart';

class AppointmentBookingScreen extends ConsumerStatefulWidget {
  const AppointmentBookingScreen({super.key});

  @override
  ConsumerState<AppointmentBookingScreen> createState() =>
      _AppointmentBookingScreenState();
}

class _AppointmentBookingScreenState
    extends ConsumerState<AppointmentBookingScreen> {
  static const _monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  static const _weekDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  static const _morningSlots = [
    _TimeSlot('6:00 Am - 7:00 Am', 'Morning', 6),
    _TimeSlot('7:00 Am - 8:00 Am', 'Morning', 7),
    _TimeSlot('8:00 Am - 9:00 Am', 'Morning', 8),
    _TimeSlot('9:00 Am - 10:00 Am', 'Morning', 9),
  ];
  static const _afternoonSlots = [
    _TimeSlot('1:00 Pm - 2:00 Pm', 'Afternoon', 13),
    _TimeSlot('2:00 Pm - 3:00 Pm', 'Afternoon', 14),
    _TimeSlot('3:00 Pm - 4:00 Pm', 'Afternoon', 15),
  ];
  static const _eveningSlots = [
    _TimeSlot('5:00 Pm - 6:00 Pm', 'Evening', 17),
    _TimeSlot('6:00 Pm - 7:00 Pm', 'Evening', 18),
    _TimeSlot('7:00 Pm - 8:00 Pm', 'Evening', 19),
  ];
  static const _allSlots = [..._morningSlots, ..._afternoonSlots, ..._eveningSlots];

  List<_SessionSelection> _sessions = const [];
  int _lastRequiredCount = -1;
  bool _loadedStoredFromApi = false;
  bool _isEditMode = true;
  bool _isSaving = false;
  bool _saveSuccess = false;
  String? _error;
  bool _editModeInitialized = false;

  int _requiredSessionCount(List<dynamic> treatmentItems) {
    if (treatmentItems.isEmpty) return 0;
    return treatmentItems
        .map((e) => (e as dynamic).quantity as int)
        .reduce((a, b) => a > b ? a : b);
  }

  BookedSlot _toBookedSlot(_SessionSelection session) {
    final day = _dayLabel(session.date);
    final date = '${session.date.day} ${_monthNames[session.date.month - 1]}';
    return BookedSlot(
      day: day,
      date: date,
      timeSlot: session.slot.label,
      period: session.slot.period,
    );
  }

  String _dayLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = DateTime(date.year, date.month, date.day);
    if (picked == today) return 'Today';
    if (picked == today.add(const Duration(days: 1))) return 'Tomorrow';
    return _weekDays[date.weekday - 1];
  }

  _TimeSlot _nextAvailableSlot(DateTime now) {
    final hour = now.hour;
    final next = _allSlots.where((slot) => slot.startHour >= hour).toList();
    if (next.isNotEmpty) return next.first;
    return _morningSlots.first;
  }

  List<_SessionSelection> _buildDefaultSessions(int count) {
    final now = DateTime.now();
    final nextSlot = _nextAvailableSlot(now);
    var primaryDate = DateTime(now.year, now.month, now.day);
    if (nextSlot.startHour < now.hour) {
      primaryDate = primaryDate.add(const Duration(days: 1));
    }
    return List.generate(count, (i) {
      return _SessionSelection(
        date: primaryDate.add(Duration(days: i * 7)),
        slot: nextSlot,
      );
    });
  }

  List<_SessionSelection> _fromBookedSlots(List<BookedSlot> booked) {
    final now = DateTime.now();
    return booked.map((slot) {
      final parsed = _parseDate(slot.date, fallback: now);
      final mapped = _allSlots.where((e) => e.label == slot.timeSlot).toList();
      return _SessionSelection(
        date: parsed,
        slot: mapped.isNotEmpty ? mapped.first : _nextAvailableSlot(now),
      );
    }).toList();
  }

  List<_SessionSelection> _fromIsoDateTimes(List<DateTime> values) {
    final now = DateTime.now();
    return values.map((d) {
      final hour = d.hour;
      final min = d.minute;
      final exact = _allSlots
          .where((slot) => slot.startHour == hour && min == 0)
          .toList();
      final fallback = _allSlots
          .where((slot) => slot.startHour >= hour)
          .toList();
      return _SessionSelection(
        date: DateTime(d.year, d.month, d.day),
        slot: exact.isNotEmpty
            ? exact.first
            : (fallback.isNotEmpty ? fallback.first : _nextAvailableSlot(now)),
      );
    }).toList();
  }

  DateTime _parseDate(String value, {required DateTime fallback}) {
    final parts = value.split(' ');
    if (parts.length != 2) return fallback;
    final day = int.tryParse(parts[0]);
    final month = _monthNames.indexOf(parts[1]) + 1;
    if (day == null || month <= 0) return fallback;
    return DateTime(fallback.year, month, day);
  }

  void _ensureInitialized(int requiredCount, List<BookedSlot> existing) {
    if (_lastRequiredCount == requiredCount && _sessions.length == requiredCount) {
      return;
    }
    _lastRequiredCount = requiredCount;
    if (requiredCount == 0) {
      _sessions = const [];
      return;
    }
    if (existing.length == requiredCount) {
      _sessions = _fromBookedSlots(existing);
      return;
    }
    _sessions = _buildDefaultSessions(requiredCount);
  }

  Future<void> _loadStoredFromBackend(int requiredCount) async {
    if (_loadedStoredFromApi || requiredCount <= 0) return;
    _loadedStoredFromApi = true;
    final session = ref.read(sessionProvider);
    final sid = session.skinAnalysisSessionId.trim();
    if (sid.isEmpty) return;
    try {
      final stored = await ref
          .read(saloonBookingApiClientProvider)
          .fetchStoredAppointment(
            sessionId: sid,
            appSessionToken: session.appSessionToken,
          );
      if (!mounted || stored.length != requiredCount) return;
      setState(() {
        _sessions = _fromIsoDateTimes(stored);
      });
      final booked = _sessions.map(_toBookedSlot).toList();
      ref.read(cartViewModelProvider).setAppointmentSessions(booked);
    } catch (_) {
      // Keep local fallback behavior if backend read fails.
    }
  }

  Future<void> _pickDate(int index) async {
    if (!_isEditMode) return;
    final now = DateTime.now();
    final initial = _sessions[index].date;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      _sessions[index] = _sessions[index].copyWith(date: picked);
    });
  }

  bool get _isComplete => _sessions.every((e) => e.slot.label.isNotEmpty);

  String _formatChipDate(DateTime d) =>
      '${_dayLabel(d)}, ${d.day} ${_monthNames[d.month - 1]}';

  Future<void> _saveAppointment({
    required int requiredCount,
    required List<dynamic> treatmentItems,
    required SessionState session,
  }) async {
    if (_isSaving) return;
    if (requiredCount <= 0 || _sessions.length != requiredCount || !_isComplete) {
      setState(() {
        _error = 'Please select date and time for every session.';
        _saveSuccess = false;
      });
      return;
    }
    setState(() {
      _isSaving = true;
      _error = null;
      _saveSuccess = false;
    });
    final booked = _sessions.map(_toBookedSlot).toList();
    final payload = <TreatmentModel, int>{
      for (final item in treatmentItems) item.treatment: item.quantity as int,
    };
    final sid = session.skinAnalysisSessionId.trim();
    try {
      if (sid.isNotEmpty) {
        await ref.read(saloonBookingApiClientProvider).saveAppointment(
              sessionId: sid,
              appSessionToken: session.appSessionToken,
              sessions: booked,
              selectedTreatments: payload,
            );
      }
      ref.read(cartViewModelProvider).setAppointmentSessions(booked);
      if (!mounted) return;
      setState(() {
        _isEditMode = false;
        _saveSuccess = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to save appointment. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartViewModelProvider);
    final session = ref.watch(sessionProvider);
    final cartCount = ref.watch(cartViewModelProvider.select((c) => c.itemCount));
    final requiredCount = _requiredSessionCount(cart.treatmentItems);
    final hasBooked =
        requiredCount > 0 && cart.appointmentSessions.length == requiredCount;
    _ensureInitialized(requiredCount, cart.appointmentSessions);
    if (!_editModeInitialized) {
      _isEditMode = !hasBooked;
      _editModeInitialized = true;
    }
    if (!_loadedStoredFromApi && cart.appointmentSessions.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadStoredFromBackend(requiredCount);
      });
    }

    return AppPageScaffold(
      child: Padding(
        padding: AppLayout.pagePadding(context),
        child: Center(
          child: ConstrainedBox(
            constraints:
                BoxConstraints(maxWidth: AppLayout.contentMaxWidth(context)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  children: [
                    Align(
                      alignment: Alignment.center,
                      child: Text(
                        'Book Appointment',
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Align(
                      alignment: Alignment.topRight,
                      child: AppGradientButton(
                        label: 'View cart ${cartCount > 0 ? '$cartCount+' : '0'}',
                        onPressed: () => context.push('/cart'),
                        minHeight: 40,
                        widthMode: AppGradientButtonWidth.fit,
                        padding: EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 8,
                        ),
                        borderRadius: 8,
                        fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 20.h),
                if (requiredCount == 0) ...[
                  GlassSection(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'No treatments selected yet.',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          'Choose treatment sessions first, then book a shared appointment schedule.',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: AppColors.textPrimary,
                              ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 14.h),
                  Align(
                    alignment: Alignment.centerRight,
                    child: AppGradientButton(
                      label: 'Back to treatments',
                      onPressed: () => context.push('/treatments'),
                      widthMode: AppGradientButtonWidth.fit,
                      minHeight: 42,
                      borderRadius: 10.r,
                    ),
                  ),
                ] else ...[
                  GlassSection(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Selected treatment sessions',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        SizedBox(height: 8.h),
                        ...cart.treatmentItems.map((item) {
                          return Padding(
                            padding: EdgeInsets.only(bottom: 6.h),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    item.treatment.name,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(color: AppColors.textPrimary),
                                  ),
                                ),
                                Text(
                                  'Qty: ${item.quantity}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        color: AppColors.textPrimary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  SizedBox(height: 12.h),
                  GlassSection(
                    child: Text(
                      'You need $requiredCount shared session${requiredCount > 1 ? 's' : ''}. '
                      'Follow-up sessions are prefilled weekly (+7 days).',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                  SizedBox(height: 12.h),
                  ...List.generate(_sessions.length, (index) {
                    final session = _sessions[index];
                    final slotGroups = <String, List<_TimeSlot>>{
                      'Morning': _morningSlots,
                      'Afternoon': _afternoonSlots,
                      'Evening': _eveningSlots,
                    };
                    final now = DateTime.now();
                    final today = DateTime(now.year, now.month, now.day);
                    final tomorrow = today.add(const Duration(days: 1));
                    final isToday = DateTime(
                          session.date.year,
                          session.date.month,
                          session.date.day,
                        ) ==
                        today;
                    final isTomorrow = DateTime(
                          session.date.year,
                          session.date.month,
                          session.date.day,
                        ) ==
                        tomorrow;
                    return Padding(
                      padding: EdgeInsets.only(bottom: 12.h),
                      child: GlassSection(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Session ${index + 1}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            SizedBox(height: 10.h),
                            Row(
                              children: [
                                Expanded(
                                  child: SelectableGlassChip(
                                    label: 'Today',
                                    selected: isToday,
                                    onTap: () {
                                      if (!_isEditMode) return;
                                      setState(() {
                                        _sessions[index] =
                                            _sessions[index].copyWith(
                                          date: today,
                                        );
                                      });
                                    },
                                    minHeight: 44.h,
                                    chipRadius: 10.r,
                                  ),
                                ),
                                SizedBox(width: 8.w),
                                Expanded(
                                  child: SelectableGlassChip(
                                    label: 'Tomorrow',
                                    selected: isTomorrow,
                                    onTap: () {
                                      if (!_isEditMode) return;
                                      setState(() {
                                        _sessions[index] =
                                            _sessions[index].copyWith(
                                          date: tomorrow,
                                        );
                                      });
                                    },
                                    minHeight: 44.h,
                                    chipRadius: 10.r,
                                  ),
                                ),
                                SizedBox(width: 8.w),
                                Expanded(
                                  child: SelectableGlassChip(
                                    label: 'Pick date',
                                    selected: !isToday && !isTomorrow,
                                    onTap: () {
                                      if (!_isEditMode) return;
                                      _pickDate(index);
                                    },
                                    minHeight: 44.h,
                                    chipRadius: 10.r,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 8.h),
                            Text(
                              _formatChipDate(session.date),
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: AppColors.textPrimary.withValues(alpha: 0.8),
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            SizedBox(height: 12.h),
                            ...slotGroups.entries.map((entry) {
                              return Padding(
                                padding: EdgeInsets.only(bottom: 10.h),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      entry.key,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: AppColors.textPrimary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    SizedBox(height: 6.h),
                                    Wrap(
                                      spacing: 8.w,
                                      runSpacing: 8.h,
                                      children: entry.value.map((slot) {
                                        return SizedBox(
                                          width: 120.w,
                                          child: SelectableGlassChip(
                                            label: slot.label,
                                            selected: session.slot.label == slot.label,
                                            onTap: () {
                                              if (!_isEditMode) return;
                                              setState(() {
                                                _sessions[index] = _sessions[index]
                                                    .copyWith(slot: slot);
                                              });
                                            },
                                            minHeight: 40.h,
                                            chipRadius: 10.r,
                                            chipPadding: EdgeInsets.symmetric(
                                              horizontal: 8.w,
                                              vertical: 6.h,
                                            ),
                                            fontSize: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.fontSize,
                                            fitLabel: true,
                                            labelMaxLines: 1,
                                            labelSoftWrap: false,
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    );
                  }),
                  SizedBox(height: 8.h),
                  Row(
                    children: [
                      Expanded(
                        child: GlassButton(
                          text: 'Back to treatments',
                          onTap: () => context.push('/treatments'),
                          radius: 10.r,
                          padding: EdgeInsets.symmetric(vertical: 12.h),
                        ),
                      ),
                      SizedBox(width: 10.w),
                      Expanded(
                        child: hasBooked
                            ? Row(
                                children: [
                                  Expanded(
                                    child: AppGradientButton(
                                      label: 'Update appointment',
                                      onPressed: _isSaving || _isEditMode
                                          ? null
                                          : () {
                                              setState(() {
                                                _isEditMode = true;
                                                _saveSuccess = false;
                                                _error = null;
                                              });
                                            },
                                      minHeight: 46.h,
                                      borderRadius: 10.r,
                                      widthMode: AppGradientButtonWidth.full,
                                    ),
                                  ),
                                  SizedBox(width: 10.w),
                                  Expanded(
                                    child: AppGradientButton(
                                      label: _isSaving ? 'Saving...' : 'Save updates',
                                      onPressed: (!_isEditMode || _isSaving)
                                          ? null
                                          : () async {
                                              await _saveAppointment(
                                                requiredCount: requiredCount,
                                                treatmentItems:
                                                    cart.treatmentItems,
                                                session: session,
                                              );
                                            },
                                      minHeight: 46.h,
                                      borderRadius: 10.r,
                                      widthMode: AppGradientButtonWidth.full,
                                    ),
                                  ),
                                ],
                              )
                            : AppGradientButton(
                                label: _isSaving ? 'Saving...' : 'Book appointment',
                                onPressed: _isSaving
                                    ? null
                                    : () async {
                                        await _saveAppointment(
                                          requiredCount: requiredCount,
                                          treatmentItems: cart.treatmentItems,
                                          session: session,
                                        );
                                      },
                                minHeight: 46.h,
                                borderRadius: 10.r,
                                widthMode: AppGradientButtonWidth.full,
                              ),
                      ),
                    ],
                  ),
                  if (_error != null) ...[
                    SizedBox(height: 10.h),
                    Text(
                      _error!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.error,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                  if (_saveSuccess) ...[
                    SizedBox(height: 10.h),
                    Text(
                      'Appointment booked successfully.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.greenAccent.shade100,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                  if (hasBooked && !_isEditMode) ...[
                    SizedBox(height: 12.h),
                    AppGradientButton(
                      label: 'Explore recommended products',
                      onPressed: () => context.push('/products'),
                      minHeight: 46.h,
                      borderRadius: 10.r,
                      widthMode: AppGradientButtonWidth.full,
                    ),
                  ],
                ],
                SizedBox(height: 20.h),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SessionSelection {
  const _SessionSelection({required this.date, required this.slot});
  final DateTime date;
  final _TimeSlot slot;

  _SessionSelection copyWith({DateTime? date, _TimeSlot? slot}) {
    return _SessionSelection(date: date ?? this.date, slot: slot ?? this.slot);
  }
}

class _TimeSlot {
  const _TimeSlot(this.label, this.period, this.startHour);
  final String label;
  final String period;
  final int startHour;
}
