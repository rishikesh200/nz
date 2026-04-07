import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'face_scan_screen.dart';

/// Android camera permission gate.
///
/// Critical: `FaceScanScreen` (and therefore the native `AndroidView` for
/// MediaPipe/CamX) is only created after permission is granted.
class FaceCameraScreen extends StatefulWidget {
  const FaceCameraScreen({super.key});

  @override
  State<FaceCameraScreen> createState() => _FaceCameraScreenState();
}

class _FaceCameraScreenState extends State<FaceCameraScreen> {
  bool isLoading = true;
  bool isGranted = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      // Web: browser will prompt for camera permission on getUserMedia().
      isLoading = false;
      isGranted = true;
      return;
    }
    _requestPermission();
  }

  Future<void> _requestPermission() async {
    setState(() {
      isLoading = true;
    });

    // Request current runtime permission status.
    final current = await Permission.camera.status;
    if (current.isGranted) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        isGranted = true;
      });
      return;
    }

    final result = await Permission.camera.request();

    if (!mounted) return;
    setState(() {
      isGranted = result.isGranted;
      isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return const FaceScanScreen();
    }
    if (isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (!isGranted) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Camera permission is required to scan your face.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _requestPermission,
                  child: const Text('Grant Camera Permission'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Permission granted: now safe to create the PlatformView.
    return const FaceScanScreen();
  }
}

