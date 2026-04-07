import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:nyufaz/features/face_analysis/services/mediapipe_face_landmarker_android.dart';
import 'package:nyufaz/features/face_analysis/services/rotation_store.dart';

class CameraControlsOverlay extends StatefulWidget {
  const CameraControlsOverlay({
    super.key,
    required this.bridge,
    required this.rotationStore,
    required this.onClose,
  });

  final MediapipeFaceLandmarkerAndroid bridge;
  final RotationStore rotationStore;
  final VoidCallback onClose;

  @override
  State<CameraControlsOverlay> createState() => _CameraControlsOverlayState();
}

class _CameraControlsOverlayState extends State<CameraControlsOverlay> {
  static const _rotations = <int>[0, 90, 180, 270];

  bool _smartAuto = true;
  int _manualRotation = 0;

  bool _loading = true;
  String? _error;
  List<NativeCameraInfo> _cameras = const [];
  NativeCameraInfo? _selected;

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
      final cams = await widget.bridge.getCameras();
      if (!mounted) return;
      setState(() {
        _cameras = cams;
        _selected = cams.isEmpty ? null : cams.first;
        _loading = false;
      });
      if (_selected != null) {
        await _applyForSelected();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load cameras';
      });
    }
  }

  Future<void> _applyForSelected() async {
    final cam = _selected;
    if (cam == null) return;

    await widget.bridge.selectCamera(cam.cameraId);
    if (_smartAuto) {
      final saved = await widget.rotationStore.getOffsetDegreesForCamera(
        cam.cameraId,
      );
      await widget.bridge.setRotationOffsetDegrees(saved);
    } else {
      await widget.bridge.setRotationOffsetDegrees(_manualRotation);
    }
  }

  Future<void> _selectCamera(NativeCameraInfo cam) async {
    setState(() => _selected = cam);
    await _applyForSelected();
  }

  Future<void> _setSmartAuto(bool value) async {
    setState(() => _smartAuto = value);
    await _applyForSelected();
  }

  Future<void> _setManual(int deg) async {
    setState(() => _manualRotation = deg);
    await _applyForSelected();
  }

  Future<void> _calibrateAndSave(int deg) async {
    final cam = _selected;
    if (cam == null) return;
    await widget.rotationStore.setOffsetDegreesForCamera(cam.cameraId, deg);
    await widget.bridge.setRotationOffsetDegrees(deg);
    if (!mounted) return;
    setState(() {
      _smartAuto = true;
      _manualRotation = deg;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Positioned(
      top: 72.h,
      right: 16.w,
      child: SafeArea(
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: 300.w.clamp(260.0, 360.0),
            padding: EdgeInsets.all(12.w),
            decoration: BoxDecoration(
              color: Colors.black54.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: _loading
                ? SizedBox(
                    height: 96.h,
                    child: const Center(child: CircularProgressIndicator()),
                  )
                : _error != null
                    ? _ErrorPane(message: _error!, onRetry: _load)
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Camera Controls',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: widget.onClose,
                                borderRadius: BorderRadius.circular(999),
                                child: Padding(
                                  padding: EdgeInsets.all(6.w),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 18.r,
                                    color: Colors.white70,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 10.h),
                          _CameraDropdown(
                            cameras: _cameras,
                            selected: _selected,
                            onSelected: _selectCamera,
                          ),
                          SizedBox(height: 10.h),
                          _ToggleRow(
                            smartAuto: _smartAuto,
                            onChanged: _setSmartAuto,
                          ),
                          SizedBox(height: 8.h),
                          if (!_smartAuto) ...[
                            Text(
                              'Manual rotation',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white70,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(height: 6.h),
                            _RotationButtons(
                              selected: _manualRotation,
                              onSelected: _setManual,
                            ),
                            SizedBox(height: 10.h),
                          ],
                          Text(
                            'Calibration (save per camera)',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.white70,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(height: 6.h),
                          Wrap(
                            spacing: 8.w,
                            runSpacing: 8.h,
                            children: _rotations
                                .map(
                                  (deg) => _CalibButton(
                                    label: '$deg°',
                                    onTap: () => _calibrateAndSave(deg),
                                  ),
                                )
                                .toList(growable: false),
                          ),
                        ],
                      ),
          ),
        ),
      ),
    );
  }
}

class _ErrorPane extends StatelessWidget {
  const _ErrorPane({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          message,
          style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white),
        ),
        SizedBox(height: 10.h),
        FilledButton(
          onPressed: onRetry,
          child: const Text('Retry'),
        ),
      ],
    );
  }
}

class _CameraDropdown extends StatelessWidget {
  const _CameraDropdown({
    required this.cameras,
    required this.selected,
    required this.onSelected,
  });

  final List<NativeCameraInfo> cameras;
  final NativeCameraInfo? selected;
  final ValueChanged<NativeCameraInfo> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (cameras.isEmpty) {
      return Text(
        'No cameras found',
        style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70),
      );
    }

    final sel = selected ?? cameras.first;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<NativeCameraInfo>(
          isExpanded: true,
          value: sel,
          dropdownColor: const Color(0xFF1B1B1B),
          iconEnabledColor: Colors.white70,
          style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white),
          items: cameras
              .map(
                (c) => DropdownMenuItem(
                  value: c,
                  child: Text(c.label.isEmpty ? c.cameraId : c.label),
                ),
              )
              .toList(growable: false),
          onChanged: (v) {
            if (v == null) return;
            onSelected(v);
          },
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({required this.smartAuto, required this.onChanged});
  final bool smartAuto;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'SmartAuto',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Switch(
            value: smartAuto,
            onChanged: onChanged,
            activeColor: const Color(0xFF1BFFB0),
          ),
        ],
      ),
    );
  }
}

class _RotationButtons extends StatelessWidget {
  const _RotationButtons({required this.selected, required this.onSelected});
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final buttons = <int>[0, 90, 180, 270];
    return Wrap(
      spacing: 8.w,
      runSpacing: 8.h,
      children: buttons
          .map(
            (deg) => _ChoiceChip(
              label: '$deg°',
              selected: selected == deg,
              onTap: () => onSelected(deg),
            ),
          )
          .toList(growable: false),
    );
  }
}

class _CalibButton extends StatelessWidget {
  const _CalibButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _ChoiceChip(label: label, selected: false, onTap: onTap);
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = selected
        ? const Color(0xFF1BFFB0).withValues(alpha: 0.20)
        : Colors.white.withValues(alpha: 0.08);
    final border = selected
        ? const Color(0xFF1BFFB0).withValues(alpha: 0.55)
        : Colors.white.withValues(alpha: 0.16);
    final textColor = selected ? const Color(0xFF1BFFB0) : Colors.white;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999.r),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999.r),
          border: Border.all(color: border),
        ),
        child: Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: textColor,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

