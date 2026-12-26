import 'package:flutter/services.dart';

/// Kecerahan layar & volume media sistem lewat MethodChannel native
/// (`MainActivity.kt`). Fallback aman bila platform tidak mendukung.
abstract final class SystemControls {
  static const _channel = MethodChannel('kyora/system');

  static Future<double> getBrightness() async {
    try {
      final value = await _channel.invokeMethod<double>('getBrightness');
      return (value ?? 0.5).clamp(0.02, 1.0);
    } catch (_) {
      return 0.5;
    }
  }

  static Future<void> setBrightness(double value) async {
    try {
      await _channel.invokeMethod<void>('setBrightness', {
        'value': value.clamp(0.02, 1.0),
      });
    } catch (_) {}
  }

  static Future<void> resetBrightness() async {
    try {
      await _channel.invokeMethod<void>('resetBrightness');
    } catch (_) {}
  }

  static Future<double> getVolume() async {
    try {
      final value = await _channel.invokeMethod<double>('getVolume');
      return (value ?? 1.0).clamp(0.0, 1.0);
    } catch (_) {
      return 1.0;
    }
  }

  static Future<void> setVolume(double value) async {
    try {
      await _channel.invokeMethod<void>('setVolume', {
        'value': value.clamp(0.0, 1.0),
      });
    } catch (_) {}
  }

  static Future<bool> openUrl(String url) async {
    try {
      final ok = await _channel.invokeMethod<bool>('openUrl', {'url': url});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> enterPip() async {
    try {
      final ok = await _channel.invokeMethod<bool>('enterPip');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}
