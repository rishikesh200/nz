import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nyufaz/core/services/voice_guidance_service.dart';

final voiceGuidanceProvider = Provider<VoiceGuidanceService>((ref) {
  final svc = VoiceGuidanceService();
  ref.onDispose(() => svc.dispose());
  return svc;
});

