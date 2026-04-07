import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:nyufaz/navigation/route_observers.dart';
import 'package:nyufaz/features/face_analysis/view/before_face_analysis_screen.dart';
import 'package:nyufaz/features/face_analysis/view/face_analysis_result_screen.dart';
import 'package:nyufaz/features/face_analysis/view/face_camera_screen.dart';
import 'package:nyufaz/features/skin_goals/view/skin_goals_screen.dart';
import 'package:nyufaz/features/summary/view/summary_screen.dart';
import 'package:nyufaz/features/welcome/view/welcome_screen.dart';
import 'package:nyufaz/features/welcome/view/analysis_launch_screen.dart';
import 'package:nyufaz/features/products/view/recommended_products_screen.dart';
import 'package:nyufaz/features/products/view/product_detail_screen.dart';
import 'package:nyufaz/features/products/models/product_model.dart';
import 'package:nyufaz/features/cart/view/cart_screen.dart';
import 'package:nyufaz/features/treatments/view/recommended_treatment_screen.dart';
import 'package:nyufaz/features/treatments/view/treatment_detail_screen.dart';
import 'package:nyufaz/features/treatments/view/package_detail_screen.dart';
import 'package:nyufaz/features/appointment/view/appointment_booking_screen.dart';
import 'package:nyufaz/features/treatments/models/treatment_model.dart';
import 'package:nyufaz/features/treatments/models/package_model.dart';
import 'package:nyufaz/features/orders/models/order_model.dart';
import 'package:nyufaz/features/orders/view/order_confirmation_screen.dart';
import 'package:nyufaz/features/orders/view/my_orders_screen.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/core/widgets/common/app_session_token_hydrator.dart';

/// Builds a fast fade page transition (replaces the default heavy slide animation).
/// During a slide transition both pages are composited simultaneously — very
/// expensive when pages contain many BackdropFilter widgets. A quick fade only
/// changes layer opacity in the compositor, which is far cheaper.
Page<void> _fadePage(LocalKey key, Widget child) => CustomTransitionPage<void>(
  key: key,
  child: child,
  transitionDuration: const Duration(milliseconds: 150),
  reverseTransitionDuration: const Duration(milliseconds: 100),
  transitionsBuilder: (_, animation, __, child) =>
      FadeTransition(opacity: animation, child: child),
);

/// Onboarding: / → /before-scan → /face-scan → /face-analysis-result → /skin-goals → /summary
/// Saloon React parity: skin-results → skin-goals → skin-routine; tab maps routine to /summary.
/// Skip goals when app-data `skin-goal` has empty `selected_fields` (straight to /summary).
/// Products:   /summary → /products → /product-detail → /cart → /order-confirmation
/// Treatments: /summary → /treatments → /treatment-detail or /package-detail → /cart
/// History:    /orders
final goRouter = GoRouter(
  initialLocation: '/',
  observers: [faceScanRouteObserver],
  routes: [
    GoRoute(
      path: '/',
      pageBuilder: (_, state) => _fadePage(
        state.pageKey,
        AppSessionTokenHydrator(
          token: _tokenFromQuery(state),
          child: const WelcomeScreen(),
        ),
      ),
    ),
    GoRoute(
      path: '/analysis-launch',
      pageBuilder: (_, state) => _fadePage(
        state.pageKey,
        AppSessionTokenHydrator(
          token: _tokenFromQuery(state),
          child: const AnalysisLaunchScreen(),
        ),
      ),
    ),
    GoRoute(
      path: '/before-scan',
      pageBuilder: (_, state) => _fadePage(
        state.pageKey,
        AppSessionTokenHydrator(
          token: _tokenFromQuery(state),
          child: const BeforeFaceAnalysisScreen(),
        ),
      ),
    ),
    GoRoute(
      path: '/face-scan',
      pageBuilder: (_, state) => _fadePage(
        state.pageKey,
        AppSessionTokenHydrator(
          token: _tokenFromQuery(state),
          child: const FaceCameraScreen(),
        ),
      ),
    ),
    GoRoute(
      path: '/face-analysis-result',
      pageBuilder: (_, state) => _fadePage(
        state.pageKey,
        AppSessionTokenHydrator(
          token: _tokenFromQuery(state),
          child: const FaceAnalysisResultScreen(),
        ),
      ),
    ),
    GoRoute(
      path: '/skin-goals',
      pageBuilder: (_, state) => _fadePage(
        state.pageKey,
        AppSessionTokenHydrator(
          token: _tokenFromQuery(state),
          child: const SkinGoalsScreen(),
        ),
      ),
    ),
    GoRoute(
      path: '/summary',
      pageBuilder: (_, state) => _fadePage(
        state.pageKey,
        AppSessionTokenHydrator(
          token: _tokenFromQuery(state),
          child: const SummaryScreen(),
        ),
      ),
    ),
    GoRoute(
      path: '/products',
      pageBuilder: (_, state) => _fadePage(
        state.pageKey,
        AppSessionTokenHydrator(
          token: _tokenFromQuery(state),
          child: const RecommendedProductsScreen(),
        ),
      ),
    ),
    GoRoute(
      path: '/cart',
      pageBuilder: (_, state) => _fadePage(
        state.pageKey,
        AppSessionTokenHydrator(
          token: _tokenFromQuery(state),
          child: const CartScreen(),
        ),
      ),
    ),
    GoRoute(
      path: '/treatments',
      pageBuilder: (_, state) => _fadePage(
        state.pageKey,
        AppSessionTokenHydrator(
          token: _tokenFromQuery(state),
          child: const RecommendedTreatmentScreen(),
        ),
      ),
    ),
    GoRoute(
      path: '/appointment',
      pageBuilder: (_, state) => _fadePage(
        state.pageKey,
        AppSessionTokenHydrator(
          token: _tokenFromQuery(state),
          child: const AppointmentBookingScreen(),
        ),
      ),
    ),
    GoRoute(
      path: '/product-detail',
      pageBuilder: (_, state) {
        final product = state.extra as ProductModel?;
        return _fadePage(
          state.pageKey,
          AppSessionTokenHydrator(
            token: _tokenFromQuery(state),
            child: product == null
                ? const SizedBox.shrink()
                : ProductDetailScreen(product: product),
          ),
        );
      },
    ),
    GoRoute(
      path: '/treatment-detail',
      pageBuilder: (_, state) {
        final treatment = state.extra as TreatmentModel?;
        return _fadePage(
          state.pageKey,
          AppSessionTokenHydrator(
            token: _tokenFromQuery(state),
            child: treatment == null
                ? const SizedBox.shrink()
                : TreatmentDetailScreen(treatment: treatment),
          ),
        );
      },
    ),
    GoRoute(
      path: '/package-detail',
      pageBuilder: (_, state) {
        final package = state.extra as PackageModel?;
        return _fadePage(
          state.pageKey,
          AppSessionTokenHydrator(
            token: _tokenFromQuery(state),
            child: package == null
                ? const SizedBox.shrink()
                : PackageDetailScreen(package: package),
          ),
        );
      },
    ),
    GoRoute(
      path: '/order-confirmation',
      pageBuilder: (_, state) {
        final order = state.extra as OrderModel?;
        return _fadePage(
          state.pageKey,
          AppSessionTokenHydrator(
            token: _tokenFromQuery(state),
            child: order == null
                ? const SizedBox.shrink()
                : OrderConfirmationScreen(order: order),
          ),
        );
      },
    ),
    GoRoute(
      path: '/orders',
      pageBuilder: (_, state) => _fadePage(
        state.pageKey,
        AppSessionTokenHydrator(
          token: _tokenFromQuery(state),
          child: const MyOrdersScreen(),
        ),
      ),
    ),
    GoRoute(
      path: '/customer-info2',
      pageBuilder: (_, state) => _fadePage(
        state.pageKey,
        AppSessionTokenHydrator(
          token: _tokenFromQuery(state),
          child: const GlassExampleScreen(),
        ),
      ),
    ),
  ],
);

String? _tokenFromQuery(GoRouterState state) {
  final qp = state.uri.queryParameters;
  final token = qp['app_session_token'] ?? qp['appSessionToken'];
  final t = token?.trim();
  return (t == null || t.isEmpty) ? null : t;
}
