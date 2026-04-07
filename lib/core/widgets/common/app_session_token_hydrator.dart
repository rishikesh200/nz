import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:nyufaz/core/providers/session_provider.dart';

/// Reads `app_session_token` from the current route/deeplink and writes it into
/// [sessionProvider] so all backend calls can be org-scoped.
///
/// This does not persist anything across app restarts (your SessionNotifier
/// currently starts fresh each launch by design).
class AppSessionTokenHydrator extends ConsumerStatefulWidget {
  const AppSessionTokenHydrator({
    super.key,
    required this.child,
    required this.token,
  });

  final Widget child;
  final String? token;

  @override
  ConsumerState<AppSessionTokenHydrator> createState() =>
      _AppSessionTokenHydratorState();
}

class _AppSessionTokenHydratorState
    extends ConsumerState<AppSessionTokenHydrator> {
  @override
  void initState() {
    super.initState();
    final token = widget.token?.trim();
    if (token != null && token.isNotEmpty) {
      // Override any fallback value so deep-link token is used.
      ref.read(sessionProvider.notifier).setAppSessionToken(token);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

