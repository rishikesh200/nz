package com.example.nyufaz

import com.example.nyufaz.facelandmarker.FaceLandmarkerPlatformViewFactory
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.platform.PlatformViewsController
import io.flutter.plugins.GeneratedPluginRegistrant

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val messenger: BinaryMessenger = flutterEngine.dartExecutor.binaryMessenger
        val registry = flutterEngine.platformViewsController.registry

        // AndroidView type used by Dart to embed native camera+MediaPipe.
        registry.registerViewFactory(
            "face_landmarker_camera_view",
            FaceLandmarkerPlatformViewFactory(messenger)
        )
    }
}
