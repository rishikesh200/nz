import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// React-like instant voice guidance:
/// - speak on message change
/// - cooldown to avoid spamming
/// - never throws
class VoiceGuidanceService {
  VoiceGuidanceService({
    FlutterTts? tts,
    this.enabled = true,
    this.cooldown = const Duration(milliseconds: 1400),
    this.language = 'en-US',
    this.rate = 0.48,
    this.pitch = 1.0,
    this.volume = 1.0,
  }) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;

  bool enabled;
  Duration cooldown;
  String language;
  double rate;
  double pitch;
  double volume;

  String _lastSpoken = '';
  DateTime? _lastSpokenAt;
  bool _configured = false;
  bool _draining = false;
  bool _forceNext = false;
  bool _disposed = false;
  String? _queued;
  Timer? _cooldownWakeTimer;

  Future<void> _ensureConfigured() async {
    if (_configured) return;
    _configured = true;
    try {
      await _tts.setLanguage(language);
      await _tts.setSpeechRate(rate);
      await _tts.setPitch(pitch);
      await _tts.setVolume(volume);
      await _tts.setQueueMode(0); // replace (best-effort; platform dependent)
    } catch (_) {
      // ignore
    }
  }

  bool _withinCooldown() {
    final last = _lastSpokenAt;
    if (last == null) return false;
    return DateTime.now().difference(last) < cooldown;
  }

  Future<void> maybeSpeak(String message) async {
    if (!enabled) return;
    final m = message.trim();
    if (m.isEmpty) return;
    if (m == _lastSpoken && _withinCooldown()) return;
    _queued = m;
    _drainQueue();
  }

  /// Speak immediately, bypassing cooldown/queue checks.
  /// Useful for critical scan milestones like "Capturing".
  Future<void> speakNow(String message) async {
    if (!enabled) return;
    final m = message.trim();
    if (m.isEmpty) return;
    _forceNext = true;
    _queued = null;
    try {
      await _tts.stop();
    } catch (e) {
      if (kDebugMode) debugPrint('[VoiceGuide] speakNow stop error: $e');
    }
    _queued = m;
    _drainQueue();
  }

  Future<void> _drainQueue() async {
    if (_draining || _disposed) return;
    _draining = true;
    try {
      while (!_disposed) {
        final next = _queued?.trim();
        if (next == null || next.isEmpty) break;
        _queued = null;

        if (!_forceNext && next == _lastSpoken && _withinCooldown()) {
          continue;
        }

        if (!_forceNext && _withinCooldown()) {
          _queued = next;
          _scheduleCooldownWake();
          break;
        }

        await _ensureConfigured();
        _lastSpoken = next;
        _lastSpokenAt = DateTime.now();
        try {
          await _tts.stop();
          await _tts.speak(next);
        } catch (e) {
          if (kDebugMode) debugPrint('[VoiceGuide] speak error: $e');
        } finally {
          _forceNext = false;
        }
      }
    } finally {
      _draining = false;
    }
  }

  void _scheduleCooldownWake() {
    _cooldownWakeTimer?.cancel();
    final last = _lastSpokenAt;
    final wait = last == null ? Duration.zero : cooldown - DateTime.now().difference(last);
    final delay = wait <= Duration.zero ? const Duration(milliseconds: 1) : wait;
    _cooldownWakeTimer = Timer(delay, () {
      _drainQueue();
    });
  }

  Future<void> stop() async {
    _queued = null;
    _forceNext = false;
    _cooldownWakeTimer?.cancel();
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    _disposed = true;
    _queued = null;
    _forceNext = false;
    _cooldownWakeTimer?.cancel();
    try {
      await _tts.stop();
    } catch (_) {}
  }
}

