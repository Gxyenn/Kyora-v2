import 'dart:async';

import 'package:flutter/widgets.dart';

/// Jam bersama untuk hiasan berulang. Beda dengan `Ticker` (minta frame di
/// setiap vsync, 60-120Hz), frame baru hanya diminta tiap [jeda]. Timer
/// hidup selama ada pendengar dan berhenti saat aplikasi di latar.
class JamHiasan extends ChangeNotifier with WidgetsBindingObserver {
  JamHiasan(this.jeda);

  static final JamHiasan salju = JamHiasan(const Duration(milliseconds: 50));
  static final JamHiasan nama = JamHiasan(const Duration(microseconds: 33334));

  final Duration jeda;
  final Stopwatch _waktu = Stopwatch()..start();
  Timer? _timer;
  bool _memantau = false;
  bool _diLatar = false;

  double get detik => _waktu.elapsedMicroseconds / 1000000;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (!_memantau) {
      _memantau = true;
      final binding = WidgetsBinding.instance..addObserver(this);
      _diLatar = _latar(binding.lifecycleState);
    }
    _sinkron();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    _sinkron();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _diLatar = _latar(state);
    _sinkron();
  }

  static bool _latar(AppLifecycleState? s) =>
      s == AppLifecycleState.hidden ||
      s == AppLifecycleState.paused ||
      s == AppLifecycleState.detached;

  void _sinkron() {
    if (hasListeners && !_diLatar) {
      _timer ??= Timer.periodic(jeda, (_) => notifyListeners());
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }
}
