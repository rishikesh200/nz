import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:http/http.dart' as http;
import 'package:nyufaz/core/config/app_config.dart';
import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/session_app_data/providers/session_app_data_providers.dart';

Future<bool> showDisclaimerBottomSheet(
  BuildContext context, {
  required String appSessionToken,
}) async {
  final accepted = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _DisclaimerDrawer(appSessionToken: appSessionToken),
  );
  return accepted == true;
}

class _DisclaimerDrawer extends ConsumerStatefulWidget {
  const _DisclaimerDrawer({required this.appSessionToken});
  final String appSessionToken;

  @override
  ConsumerState<_DisclaimerDrawer> createState() => _DisclaimerDrawerState();
}

class _DisclaimerDrawerState extends ConsumerState<_DisclaimerDrawer> {
  bool _accepted = false;
  String? _disclaimerText;
  bool _loadingDisclaimer = true;

  static const _fallbackNotice =
      'Nyufaz uses specialized AI to assess your skin health. Facial data is processed securely and retained for progress comparison.';

  @override
  void initState() {
    super.initState();
    _loadDisclaimer();
  }

  Future<void> _loadDisclaimer() async {
    try {
      final base = AppConfig.faceAnalysisBaseUrl.replaceAll(RegExp(r'/$'), '');
      final res = await http
          .get(Uri.parse('$base/api/salon/config/disclaimer'))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return;
      final decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['disclaimer_modal'] is String) {
        _disclaimerText = (decoded['disclaimer_modal'] as String).trim();
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _loadingDisclaimer = false);
  }

  @override
  Widget build(BuildContext context) {
    final token = widget.appSessionToken.trim();
    final captureAsync =
        token.isEmpty ? const AsyncValue.data(null) : ref.watch(captureAppDataProvider(token));
    final noticeText = captureAsync.valueOrNull?.textAreaPlainText;

    final screenH = MediaQuery.sizeOf(context).height;
    // Keep it compact like the reference: avoid taking the full screen height.
    final height = (screenH * 0.82).clamp(520.0, screenH - 40.0);
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          height: height,
          width: MediaQuery.sizeOf(context).width,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(18.r)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(16.w, 14.h, 12.w, 14.h),
                decoration: BoxDecoration(
                  color: const Color(0xFFE91E63),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(18.r),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      'Instructions',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    InkWell(
                      onTap: () => Navigator.of(context).pop(false),
                      borderRadius: BorderRadius.circular(99),
                      child: Container(
                        width: 30.w,
                        height: 30.w,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.close,
                          size: 17.sp,
                          color: const Color(0xFFE91E63),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(26.w, 14.h, 16.w, 16.h),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _InstructionTile(
                              icon: Icons.face_retouching_off_outlined,
                              text:
                                  'Remove eyewear and ensure your hair is pulled back to expose your full face',
                            ),
                          ),
                          SizedBox(width: 10.w),
                          Expanded(
                            child: _InstructionTile(
                              icon: Icons.wb_sunny_outlined,
                              text:
                                  'Position yourself in a bright area for the most accurate skin analysis results',
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 12.h),
                      _ConsentCard(
                        title: 'Privacy and Consent',
                        body: (captureAsync.isLoading || _loadingDisclaimer)
                            ? 'Loading...'
                            : (noticeText?.isNotEmpty == true
                                  ? noticeText!
                                  : _fallbackNotice),
                      ),
                      SizedBox(height: 12.h),
                      _MedicalCard(
                        title: 'Medical Disclaimer',
                        body: (_disclaimerText?.isNotEmpty == true)
                            ? _disclaimerText!
                            : 'The Service is provided for informational and educational purposes only. It is NOT intended to be a substitute for professional medical advice, diagnosis, or treatment. Always consult with a qualified dermatologist or medical professional for any health-related concerns.',
                      ),
                      SizedBox(height: 15.h),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SizedBox(
                            // width: 28.w,
                            // height: 28.w,
                            child: Transform.scale(
                              scale: 1.3,
                              child: Checkbox(
                                value: _accepted,
                                onChanged: (v) =>
                                    setState(() => _accepted = v == true),
                                activeColor: const Color(0xFFE91E63),
                                side: const BorderSide(
                                  color: Color(0xFFA8A8AD),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: 1.w),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                text: 'I accept the ',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: const Color(0xFF4A4A4F)),
                                children: [
                                  TextSpan(
                                    text: 'Terms & Conditions',
                                    style: const TextStyle(
                                      color: Color(0xFFE91E63),
                                      decoration: TextDecoration.underline,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    recognizer: TapGestureRecognizer()
                                      ..onTap = () {},
                                  ),
                                  const TextSpan(text: ' and Consent'),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (!_accepted) ...[
                        SizedBox(height: 10.h),
                        Text(
                          'Please accept the Privacy & Consent checkbox to continue.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: const Color(0xFFE91E63),
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Container(height: 1, color: const Color(0xFFDFDFE3)),
              Padding(
                padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 14.h),
                child: Row(
                  children: [
                    Expanded(
                      child: GlassButton(
                        text: 'Cancel',
                        onTap: () => Navigator.of(context).pop(false),
                        radius: 10.r,
                        padding: EdgeInsets.symmetric(vertical: 12.h),
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: AbsorbPointer(
                        absorbing: !_accepted,
                        child: Opacity(
                          opacity: _accepted ? 1.0 : 0.45,
                          child: AppGradientButton(
                            label: 'Continue',
                            onPressed: _accepted
                                ? () => Navigator.of(context).pop(true)
                                : null,
                            minHeight: 46.h,
                            borderRadius: 10.r,
                            widthMode: AppGradientButtonWidth.full,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InstructionTile extends StatelessWidget {
  const _InstructionTile({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(color: const Color(0xFFE1E4EA)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(
            icon,
            size: 34.sp,
            color: icon == Icons.wb_sunny_outlined
                ? const Color(0xFFF2A10A)
                : const Color(0xFF1D1D1F),
          ),
          SizedBox(height: 10.h),
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: const Color(0xFF2E3748),
              height: 1.35,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _ConsentCard extends StatelessWidget {
  const _ConsentCard({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F6FA),
        borderRadius: BorderRadius.circular(10.r),
        border: Border(
          left: BorderSide(color: const Color(0xFFE91E63), width: 3.w),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: const Color(0xFF1F2A3D),
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 8.h),
          Text(
            body,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: const Color(0xFF374055),
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _MedicalCard extends StatelessWidget {
  const _MedicalCard({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: const Color(0xFFFBF2E4),
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(color: const Color(0xFFE8CFA4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: const Color(0xFF1F2A3D),
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 8.h),
          Text(
            body,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: const Color(0xFF374055),
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
