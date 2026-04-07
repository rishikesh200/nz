// import 'package:flutter/material.dart';
// import 'package:flutter_riverpod/flutter_riverpod.dart';
// import 'package:flutter_screenutil/flutter_screenutil.dart';
// import 'package:go_router/go_router.dart';

// import 'package:nyufaz/core/layout/app_layout.dart';
// import 'package:nyufaz/core/providers/session_provider.dart';
// import 'package:nyufaz/core/theme/app_colors.dart';
// import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';
// import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
// import 'package:nyufaz/core/widgets/common/glass_surface.dart';

// /// Customer Info — collected after face analysis, before summary.
// /// Name, Phone, Email.
// class CustomerInfoScreen extends ConsumerStatefulWidget {
//   const CustomerInfoScreen({super.key});

//   @override
//   ConsumerState<CustomerInfoScreen> createState() =>
//       _CustomerInfoScreenState();
// }

// class _CustomerInfoScreenState extends ConsumerState<CustomerInfoScreen> {
//   final _nameController = TextEditingController();
//   final _phoneController = TextEditingController();
//   final _emailController = TextEditingController();

//   String? _nameError;
//   String? _phoneError;
//   String? _emailError;

//   @override
//   void initState() {
//     super.initState();
//     final session = ref.read(sessionProvider);
//     _nameController.text = session.customerName;
//     _phoneController.text = session.customerPhone;
//     _emailController.text = session.customerEmail;
//   }

//   @override
//   void dispose() {
//     _nameController.dispose();
//     _phoneController.dispose();
//     _emailController.dispose();
//     super.dispose();
//   }

//   void _onContinue() {
//     final name = _nameController.text.trim();
//     final phone = _phoneController.text.trim();
//     final email = _emailController.text.trim();

//     setState(() {
//       _nameError = name.isEmpty ? 'Name is required' : null;
//       _phoneError = phone.isEmpty ? 'Phone is required' : null;
//       _emailError = email.isEmpty ? 'Email is required' : null;
//     });

//     if (_nameError != null || _phoneError != null || _emailError != null) {
//       return;
//     }

//     ref.read(sessionProvider.notifier).updateCustomerContact(
//           name: name,
//           phone: phone,
//           email: email,
//         );
//     context.push('/summary');
//   }

//   @override
//   Widget build(BuildContext context) {
//     return AppPageScaffold(
//       child: Padding(
//         padding: EdgeInsets.symmetric(vertical: 10.h),
//         child: Center(
//           child: ConstrainedBox(
//             constraints: BoxConstraints(
//               maxWidth: AppLayout.contentMaxWidth(context),
//             ),
//             child: Padding(
//               padding: EdgeInsets.symmetric(horizontal: 17),
//               child: Column(
//                 mainAxisSize: MainAxisSize.min,
//                 crossAxisAlignment: CrossAxisAlignment.center,
//                 children: [
//                   Text(
//                     'Customer Info',
//                     style: Theme.of(context).textTheme.headlineMedium?.copyWith(
//                           color: AppColors.textSecondary,
//                           fontWeight: FontWeight.bold,
//                         ),
//                     textAlign: TextAlign.center,
//                   ),
//                   SizedBox(height: 40),
//                   _buildSection(
//                     title: 'Name',
//                     required: true,
//                     errorText: _nameError,
//                     child: SizedBox(
//                       width: 320.w,
//                       child: GlassInput(
//                         hint: 'Enter customer name',
//                         controller: _nameController,
//                         onChanged: (_) {
//                           if (_nameError == null) return;
//                           setState(() => _nameError = null);
//                         },
//                         fontSize:
//                             Theme.of(context).textTheme.bodyLarge?.fontSize,
//                         radius: 12.r,
//                         contentPadding: EdgeInsets.symmetric(
//                           horizontal: 2,
//                           vertical: 3,
//                         ),
//                         padding: EdgeInsets.symmetric(
//                           horizontal: 8,
//                           vertical: 8,
//                         ),
//                       ),
//                     ),
//                   ),
//                   SizedBox(height: 40),
//                   _buildSection(
//                     title: 'Phone',
//                     required: true,
//                     errorText: _phoneError,
//                     child: SizedBox(
//                       width: 320.w,
//                       child: GlassInput(
//                         hint: 'Enter phone number',
//                         controller: _phoneController,
//                         keyboardType: TextInputType.phone,
//                         onChanged: (_) {
//                           if (_phoneError == null) return;
//                           setState(() => _phoneError = null);
//                         },
//                         fontSize:
//                             Theme.of(context).textTheme.bodyLarge?.fontSize,
//                         radius: 12.r,
//                         contentPadding: EdgeInsets.symmetric(
//                           horizontal: 2,
//                           vertical: 3,
//                         ),
//                         padding: EdgeInsets.symmetric(
//                           horizontal: 8,
//                           vertical: 8,
//                         ),
//                       ),
//                     ),
//                   ),
//                   SizedBox(height: 40),
//                   _buildSection(
//                     title: 'Email',
//                     required: true,
//                     errorText: _emailError,
//                     child: SizedBox(
//                       width: 320.w,
//                       child: GlassInput(
//                         hint: 'Enter email',
//                         controller: _emailController,
//                         keyboardType: TextInputType.emailAddress,
//                         onChanged: (_) {
//                           if (_emailError == null) return;
//                           setState(() => _emailError = null);
//                         },
//                         fontSize:
//                             Theme.of(context).textTheme.bodyLarge?.fontSize,
//                         radius: 12.r,
//                         contentPadding: EdgeInsets.symmetric(
//                           horizontal: 2,
//                           vertical: 3,
//                         ),
//                         padding: EdgeInsets.symmetric(
//                           horizontal: 8,
//                           vertical: 8,
//                         ),
//                       ),
//                     ),
//                   ),
//                   SizedBox(height: 48),
//                   AppGradientButton(
//                     label: 'Continue',
//                     onPressed: _onContinue,
//                     minHeight: 56,
//                     borderRadius: 12.r,
//                     padding: EdgeInsets.symmetric(horizontal: 48, vertical: 8),
//                     fontSize: Theme.of(context).textTheme.labelLarge?.fontSize,
//                     widthMode: AppGradientButtonWidth.fit,
//                   ),
//                   SizedBox(height: 100),
//                 ],
//               ),
//             ),
//           ),
//         ),
//       ),
//     );
//   }

//   Widget _buildSection({
//     required String title,
//     required Widget child,
//     bool required = false,
//     String? errorText,
//   }) {
//     return Column(
//       crossAxisAlignment: CrossAxisAlignment.start,
//       children: [
//         _sectionLabel(title, required: required),
//         if (errorText != null) ...[
//           const SizedBox(height: 6),
//           Text(
//             errorText,
//             style: Theme.of(context).textTheme.bodySmall?.copyWith(
//                   color: Theme.of(context).colorScheme.error,
//                   fontWeight: FontWeight.w700,
//                 ),
//           ),
//         ],
//         const SizedBox(height: 12),
//         child,
//       ],
//     );
//   }

//   Widget _sectionLabel(String text, {required bool required}) {
//     final baseStyle = Theme.of(context).textTheme.labelLarge;
//     if (!required) return Text(text, style: baseStyle);

//     return Text.rich(
//       TextSpan(
//         children: [
//           TextSpan(text: text, style: baseStyle),
//           TextSpan(
//             text: ' *',
//             style: baseStyle?.copyWith(
//               color: Theme.of(context).colorScheme.error,
//               fontWeight: FontWeight.w900,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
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

/// Customer Info — collected after face analysis, before summary.
/// Name, Phone, Email.
class CustomerInfoScreen extends ConsumerStatefulWidget {
  const CustomerInfoScreen({super.key});

  @override
  ConsumerState<CustomerInfoScreen> createState() => _CustomerInfoScreenState();
}

class _CustomerInfoScreenState extends ConsumerState<CustomerInfoScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();

  String? _nameError;
  String? _phoneError;
  String? _emailError;

  @override
  void initState() {
    super.initState();
    final session = ref.read(sessionProvider);
    _nameController.text = session.customerName;
    _phoneController.text = session.customerPhone;
    _emailController.text = session.customerEmail;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _onContinue() {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final email = _emailController.text.trim();

    final phoneRegex = RegExp(r'^\d{10}$');
    final emailRegex = RegExp(r'^[\w.+-]+@[\w-]+\.[a-zA-Z]{2,}$');

    setState(() {
      _nameError = name.isEmpty ? 'Name is required' : null;
      _phoneError = phone.isEmpty
          ? 'Phone is required'
          : !phoneRegex.hasMatch(phone)
          ? 'Phone must be exactly 10 digits'
          : null;
      _emailError = email.isEmpty
          ? 'Email is required'
          : !emailRegex.hasMatch(email)
          ? 'Enter a valid email address'
          : null;
    });

    if (_nameError != null || _phoneError != null || _emailError != null) {
      return;
    }

    ref
        .read(sessionProvider.notifier)
        .updateCustomerContact(name: name, phone: phone, email: email);
    context.push('/summary');
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 10.h),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AppLayout.contentMaxWidth(context),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 17),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    'Customer Info',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 40),
                  _buildSection(
                    title: 'Name',
                    required: true,
                    errorText: _nameError,
                    child: SizedBox(
                      width: 320.w,
                      child: GlassInput(
                        hint: 'Enter customer name',
                        controller: _nameController,
                        onChanged: (_) {
                          if (_nameError == null) return;
                          setState(() => _nameError = null);
                        },
                        fontSize: Theme.of(
                          context,
                        ).textTheme.bodyLarge?.fontSize,
                        radius: 12.r,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 3,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 40),
                  _buildSection(
                    title: 'Phone',
                    required: true,
                    errorText: _phoneError,
                    child: SizedBox(
                      width: 320.w,
                      child: GlassInput(
                        hint: 'Enter phone number',
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        onChanged: (_) {
                          if (_phoneError == null) return;
                          setState(() => _phoneError = null);
                        },
                        fontSize: Theme.of(
                          context,
                        ).textTheme.bodyLarge?.fontSize,
                        radius: 12.r,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 3,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 40),
                  _buildSection(
                    title: 'Email',
                    required: true,
                    errorText: _emailError,
                    child: SizedBox(
                      width: 320.w,
                      child: GlassInput(
                        hint: 'Enter email',
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        onChanged: (_) {
                          if (_emailError == null) return;
                          setState(() => _emailError = null);
                        },
                        fontSize: Theme.of(
                          context,
                        ).textTheme.bodyLarge?.fontSize,
                        radius: 12.r,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 3,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 48),
                  AppGradientButton(
                    label: 'Continue',
                    onPressed: _onContinue,
                    minHeight: 56,
                    borderRadius: 12.r,
                    padding: EdgeInsets.symmetric(horizontal: 48, vertical: 8),
                    fontSize: Theme.of(context).textTheme.labelLarge?.fontSize,
                    widthMode: AppGradientButtonWidth.fit,
                  ),
                  SizedBox(height: 100),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required Widget child,
    bool required = false,
    String? errorText,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(title, required: required),
        if (errorText != null) ...[
          const SizedBox(height: 6),
          Text(
            errorText,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        const SizedBox(height: 12),
        child,
      ],
    );
  }

  Widget _sectionLabel(String text, {required bool required}) {
    final baseStyle = Theme.of(context).textTheme.labelLarge;
    if (!required) return Text(text, style: baseStyle);

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text, style: baseStyle),
          TextSpan(
            text: ' *',
            style: baseStyle?.copyWith(
              color: Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}
