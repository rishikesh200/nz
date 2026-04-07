import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nyufaz/core/services/local_storage_service.dart';
import 'package:nyufaz/core/theme/app_theme.dart';
import 'package:nyufaz/navigation/app_router.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const NyufazApp(),
    ),
  );
}

class NyufazApp extends StatelessWidget {
  const NyufazApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(820, 1180),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return MaterialApp.router(
          title: 'NYUFAZ',
          theme: AppTheme.theme(context),
          routerConfig: goRouter,
        );
      },
    );
  }
}
