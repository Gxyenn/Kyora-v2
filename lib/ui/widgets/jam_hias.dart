import 'dart:async';

import 'package:flutter/animation.dart';
import 'package:flutter/widgets.dart';

/// Satu detak ~30fps untuk semua hiasan yang berputar terus. Ticker biasa
/// meminta frame di tiap vsync (60–120 Hz) walau gerakannya pelan, dan itu
/// yang membuat HP panas. Timer hanya aktif selama ada pendengar.
class DenyutHias {
  DenyutHias._();

  static const jeda = Duration(milliseconds: 33);
  static final Set<VoidCallback> _pendengar = {};
  static Timer? _timer;

  static void daftar(VoidCallback f) {
    _pendengar.add(f);
    _timer ??= Timer.periodic(jeda, _detak);
  }

  static void lepas(VoidCallback f) {
    _pendengar.remove(f);
    if (_pendengar.isEmpty) {
      _timer?.cancel();
      _timer = null;
    }
  }

  static void _detak(Timer _) {
    final status = WidgetsBinding.instance.lifecycleState;
    if (status == AppLifecycleState.paused ||
        status == AppLifecycleState.hidden ||
        status == AppLifecycleState.detached) {
      return;
    }
    for (final f in _pendengar.toList(growable: false)) {
      f();
    }
  }
}

/// Pengganti `AnimationController` untuk putaran hiasan: nilai dan periodenya
/// sama, tetapi hanya maju mengikuti [DenyutHias].
class PutaranHemat extends Animation<double>
    with
        AnimationEagerListenerMixin,
        AnimationLocalListenersMixin,
        AnimationLocalStatusListenersMixin {
  PutaranHemat({
    required this.duration,
    this.lowerBound = 0,
    this.upperBound = 1,
    double? value,
  }) : _value = value ?? lowerBound;

  Duration duration;
  final double lowerBound, upperBound;
  double _value;
  double _posisi = 0;
  bool _balik = false;
  bool _jalan = false;
  bool _senyap = false;
  bool _terdaftar = false;

  @override
  double get value => _value;

  set value(double v) {
    _value = v.clamp(lowerBound, upperBound);
    notifyListeners();
  }

  @override
  bool get isAnimating => _jalan;

  @override
  AnimationStatus get status =>
      _jalan ? AnimationStatus.forward : AnimationStatus.dismissed;

  /// `true` saat layar tertutup atau tabnya tidak tampil (`TickerMode` mati).
  set senyap(bool v) {
    _senyap = v;
    _sinkron();
  }

  void repeat({bool reverse = false}) {
    _balik = reverse;
    _posisi = (_value - lowerBound) / (upperBound - lowerBound);
    _jalan = true;
    _sinkron();
  }

  void stop() {
    _jalan = false;
    _sinkron();
  }

  void _sinkron() {
    final perlu = _jalan && !_senyap;
    if (perlu == _terdaftar) return;
    _terdaftar = perlu;
    if (perlu) {
      DenyutHias.daftar(_maju);
    } else {
      DenyutHias.lepas(_maju);
    }
  }

  void _maju() {
    final periode = _balik ? 2.0 : 1.0;
    _posisi =
        (_posisi + DenyutHias.jeda.inMicroseconds / duration.inMicroseconds) %
        periode;
    final p = _posisi > 1 ? 2 - _posisi : _posisi;
    _value = lowerBound + (upperBound - lowerBound) * p;
    notifyListeners();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
