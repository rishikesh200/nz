import 'package:flutter/material.dart';

/// Used by [GoRouter] and [FaceScanScreen] so the camera is only active when the capture screen is visible.
final RouteObserver<ModalRoute<void>> faceScanRouteObserver =
    RouteObserver<ModalRoute<void>>();
