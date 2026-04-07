import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/cart/models/booked_slot.dart';
import 'package:nyufaz/core/theme/app_colors.dart';

enum SlotBookingAction { addToCart, proceedToCheckout }

class SlotBookingResult {
  const SlotBookingResult({required this.action, required this.slot});

  final SlotBookingAction action;
  final BookedSlot slot;
}

/// Shows a modal bottom sheet for booking a treatment/package slot.
/// Returns a [SlotBookingResult] on confirm, or null if the user cancels.
Future<SlotBookingResult?> showSlotBookingSheet(
  BuildContext context, {
  required String itemName,
}) {
  return showModalBottomSheet<SlotBookingResult?>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SlotBookingSheet(itemName: itemName),
  );
}

// ─────────────────────────────────────────────────────────────────────────────

class _SlotBookingSheet extends StatefulWidget {
  const _SlotBookingSheet({required this.itemName});
  final String itemName;

  @override
  State<_SlotBookingSheet> createState() => _SlotBookingSheetState();
}

class _SlotBookingSheetState extends State<_SlotBookingSheet> {
  late List<_DayOption> _days;
  int _selectedDayIndex = -1;
  String? _selectedTimeSlot;
  String? _selectedPeriod;
  String? _dayError;
  String? _timeError;

  static const _morningSlots = [
    '6:00 Am - 7:00 Am',
    '7:00 Am - 8:00 Am',
    '8:00 Am - 9:00 Am',
    '9:00 Am - 10:00 Am',
  ];
  static const _afternoonSlots = [
    '1:00 Pm - 2:00 Pm',
    '2:00 Pm - 3:00 Pm',
    '3:00 Pm - 4:00 Pm',
  ];
  static const _eveningSlots = [
    '5:00 Pm - 6:00 Pm',
    '6:00 Pm - 7:00 Pm',
    '7:00 Pm - 8:00 Pm',
  ];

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

  @override
  void initState() {
    super.initState();
    _days = _buildDays();
  }

  List<_DayOption> _buildDays() {
    final now = DateTime.now();
    final tomorrow = now.add(const Duration(days: 1));
    return [
      _DayOption(
        label: 'Today',
        date: '${now.day} ${_monthNames[now.month - 1]}',
      ),
      _DayOption(
        label: 'Tomorrow',
        date: '${tomorrow.day} ${_monthNames[tomorrow.month - 1]}',
      ),
      _DayOption(label: 'Custom Date', date: '📅'),
    ];
  }

  void _cancel() => Navigator.of(context).pop(null);

  Future<void> _setDay(int i) async {
    if (i == 2) {
      final picked = await showDatePicker(
        context: context,
        initialDate: DateTime.now().add(const Duration(days: 2)),
        firstDate: DateTime.now().add(const Duration(days: 2)),
        lastDate: DateTime.now().add(const Duration(days: 365)),
      );
      if (picked != null) {
        setState(() {
          // Update the "Pick Date" chip to show the chosen date
          _days[2] = _DayOption(
            label: _weekDays[picked.weekday - 1],
            date: '${picked.day} ${_monthNames[picked.month - 1]}',
          );
          _selectedDayIndex = 2;
          _dayError = null;
        });
      }
      return;
    }
    setState(() {
      _selectedDayIndex = i;
      // Reset pick date chip if user switches back
      _days[2] = _DayOption(label: 'Custom Date', date: '📅');
      _dayError = null;
    });
  }

  void _setTime(String period, String slot) {
    setState(() {
      _selectedTimeSlot = slot;
      _selectedPeriod = period;
      _timeError = null;
    });
  }

  bool _validate() {
    final dayOk = _selectedDayIndex >= 0;
    final timeOk = _selectedTimeSlot != null && _selectedPeriod != null;

    setState(() {
      _dayError = dayOk ? null : 'Please select a day';
      _timeError = timeOk ? null : 'Please select a time slot';
    });

    return dayOk && timeOk;
  }

  BookedSlot _buildSlot() {
    final day = _days[_selectedDayIndex];
    return BookedSlot(
      day: day.label,
      date: day.date,
      timeSlot: _selectedTimeSlot!,
      period: _selectedPeriod!,
    );
  }

  void _addToCart() {
    if (!_validate()) return;
    Navigator.of(context).pop(
      SlotBookingResult(
        action: SlotBookingAction.addToCart,
        slot: _buildSlot(),
      ),
    );
  }

  void _proceedToCheckout() {
    if (!_validate()) return;
    Navigator.of(context).pop(
      SlotBookingResult(
        action: SlotBookingAction.proceedToCheckout,
        slot: _buildSlot(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    double vh(num v) => isLandscape ? v.r : v.h;
    double vw(num v) => isLandscape ? v.r : v.w;

    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.6,
      maxChildSize: 0.97,
      builder: (context, scrollController) {
        final sheetContent = ClipRRect(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    const Color(0xFFFF80AA).withValues(alpha: 0.85),
                    const Color(0xFFB88BA8).withValues(alpha: 0.85),
                    const Color(0xFF55CDDD).withValues(alpha: 0.85),
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ),
              ),
              child: Column(
                children: [
                  // Drag handle
                  Padding(
                    padding: EdgeInsets.only(top: vh(12), bottom: vh(8)),
                    child: Container(
                      width: vw(40),
                      height: vh(4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(2.r),
                      ),
                    ),
                  ),

                  // Scrollable content
                  Expanded(
                    child: SingleChildScrollView(
                      controller: scrollController,
                      padding: EdgeInsets.fromLTRB(vw(16), vh(4), vw(16), 0),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: isLandscape ? 720.0 : double.infinity,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // ── Main glass card ─────────────────────────────
                              GlassSection(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Choose Slot',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .headlineMedium
                                                    ?.copyWith(
                                                      color:
                                                          AppColors.textPrimary,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                              ),
                                              SizedBox(height: 2.h),
                                              Text(
                                                widget.itemName,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyLarge
                                                    ?.copyWith(
                                                      color:
                                                          AppColors.textPrimary,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        AppGradientButton(
                                          label: 'X',
                                          onPressed: _cancel,
                                          minHeight: 34,
                                          fontSize: 14,
                                          borderRadius: 6,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 6,
                                          ),
                                          widthMode: AppGradientButtonWidth.fit,
                                        ),
                                      ],
                                    ),

                                    SizedBox(height: vh(20)),

                                    // ── Select a Day ──────────────────────────
                                    Text(
                                      'Select a Day',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyLarge
                                          ?.copyWith(
                                            color: AppColors.textPrimary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    SizedBox(height: vh(10)),
                                    SizedBox(
                                      height: vh(70),
                                      child: ScrollConfiguration(
                                        behavior:
                                            ScrollConfiguration.of(
                                              context,
                                            ).copyWith(
                                              dragDevices: {
                                                PointerDeviceKind.touch,
                                                PointerDeviceKind.mouse,
                                                PointerDeviceKind.trackpad,
                                                PointerDeviceKind.stylus,
                                              },
                                            ),
                                        child: ListView.separated(
                                          scrollDirection: Axis.horizontal,
                                          physics:
                                              const BouncingScrollPhysics(),
                                          itemCount: _days.length,
                                          separatorBuilder: (_, __) =>
                                              SizedBox(width: vw(8)),
                                          itemBuilder: (_, i) {
                                            final day = _days[i];
                                            final chipWidth = isLandscape
                                                ? 120.0
                                                : vw(100);
                                            return SizedBox(
                                              width: chipWidth,
                                              child: SelectableGlassChip(
                                                label:
                                                    '${day.label}\n${day.date}',
                                                selected:
                                                    _selectedDayIndex == i,
                                                onTap: () => _setDay(i),
                                                minHeight: vh(70),
                                                chipRadius: 12.r,
                                                chipPadding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 8,
                                                    ),
                                                fontSize: 11.sp,
                                                labelMaxLines: 2,
                                                labelSoftWrap: true,
                                                labelOverflow:
                                                    TextOverflow.visible,
                                                fitLabel: true,
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                    if (_dayError != null) ...[
                                      SizedBox(height: vh(8)),
                                      Text(
                                        _dayError!,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.error,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ],

                                    SizedBox(height: vh(20)),
                                    Divider(
                                      color: Colors.white.withValues(
                                        alpha: 0.25,
                                      ),
                                      height: 1,
                                    ),
                                    SizedBox(height: vh(20)),

                                    // ── Select a Time Slot ────────────────────
                                    Text(
                                      'Select a Time Slot',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyLarge
                                          ?.copyWith(
                                            color: AppColors.textPrimary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    SizedBox(height: vh(14)),

                                    _TimeSlotGroup(
                                      label: 'Morning',
                                      slots: _morningSlots,
                                      selectedSlot: _selectedPeriod == 'Morning'
                                          ? _selectedTimeSlot
                                          : null,
                                      onSelect: (s) => _setTime('Morning', s),
                                    ),
                                    SizedBox(height: vh(16)),
                                    _TimeSlotGroup(
                                      label: 'Afternoon',
                                      slots: _afternoonSlots,
                                      selectedSlot:
                                          _selectedPeriod == 'Afternoon'
                                          ? _selectedTimeSlot
                                          : null,
                                      onSelect: (s) => _setTime('Afternoon', s),
                                    ),
                                    SizedBox(height: vh(16)),
                                    _TimeSlotGroup(
                                      label: 'Evening',
                                      slots: _eveningSlots,
                                      selectedSlot: _selectedPeriod == 'Evening'
                                          ? _selectedTimeSlot
                                          : null,
                                      onSelect: (s) => _setTime('Evening', s),
                                    ),
                                    if (_timeError != null) ...[
                                      SizedBox(height: vh(10)),
                                      Text(
                                        _timeError!,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.error,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),

                              SizedBox(height: vh(20)),

                              // ── Actions ──────────────────────────────────────
                              Row(
                                children: [
                                  // GlassButton(text: 'Skip', onTap: _skip),
                                  Expanded(
                                    child: AppGradientButton(
                                      label: 'Add to cart',
                                      onPressed: _addToCart,
                                      minHeight: 50,
                                      fontSize:
                                          Theme.of(
                                            context,
                                          ).textTheme.bodyLarge?.fontSize ??
                                          14.sp,
                                      borderRadius: 10,
                                      widthMode: AppGradientButtonWidth.full,
                                    ),
                                  ),
                                  SizedBox(width: vw(12)),
                                  Expanded(
                                    child: AppGradientButton(
                                      label: 'Proceed to checkout  →',
                                      onPressed: _proceedToCheckout,
                                      minHeight: 50,
                                      fontSize:
                                          Theme.of(
                                            context,
                                          ).textTheme.bodyLarge?.fontSize ??
                                          14.sp,
                                      borderRadius: 10,
                                      widthMode: AppGradientButtonWidth.full,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: vh(28)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        // In landscape, constrain sheet width and center so content/chips have room
        if (isLandscape) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: sheetContent,
            ),
          );
        }
        return sheetContent;
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _TimeSlotGroup extends StatelessWidget {
  const _TimeSlotGroup({
    required this.label,
    required this.slots,
    required this.selectedSlot,
    required this.onSelect,
  });

  final String label;
  final List<String> slots;
  final String? selectedSlot;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    double vh(num v) => isLandscape ? v.r : v.h;
    double vw(num v) => isLandscape ? v.r : v.w;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        SizedBox(height: vh(8)),
        LayoutBuilder(
          builder: (context, constraints) {
            // Fewer columns in portrait so each chip is wider; more in landscape
            final crossAxisCount = isLandscape ? 5 : 3;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: vw(10),
                mainAxisSpacing: vh(10),
                mainAxisExtent: vh(44),
              ),
              itemCount: slots.length,
              itemBuilder: (context, index) {
                final slot = slots[index];
                return SelectableGlassChip(
                  label: slot,
                  selected: selectedSlot == slot,
                  onTap: () => onSelect(slot),
                  minHeight: vh(44),
                  chipRadius: 12,
                  chipPadding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 6,
                  ),
                  fitLabel: true,
                  labelMaxLines: 1,
                  labelSoftWrap: false,
                  labelOverflow: TextOverflow.visible,
                  fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
                );
              },
            );
          },
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _DayOption {
  const _DayOption({required this.label, required this.date});
  final String label;
  final String date;
}
