import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../screens/chat_manager_screen.dart';
import '../theme.dart';

/// Jeda ikon popup menyembunyikan diri tanpa sentuhan (Kotlin
/// `JEDA_IKON_OTOMATIS_MS`, diadopsi owner).
const jedaIkonPopupOtomatis = Duration(seconds: 8);

/// Jeda jendela popup menutup sendiri tanpa sentuhan (Kotlin
/// `JEDA_POPUP_OTOMATIS_MS`, diadopsi owner). Keyboard terbuka menahan
/// hitungan ini karena pengguna sedang menulis.
const jedaJendelaPopupOtomatis = Duration(seconds: 30);

/// Ukuran jendela popup chat — samakan Kotlin `FloatingChatPopupOverlay`:
/// lebar 70% layar dibatasi 220–252, tinggi 40% layar dibatasi 200–300
/// dan tidak melebihi ruang di atas [clearanceBawah] + inset atas.
Size ukuranJendelaPopupChat(
  Size layar, {
  required double clearanceBawah,
  double insetAtas = 0,
}) {
  final lebar = (layar.width * 0.70).clamp(220.0, 252.0);
  final tinggiMaksTersedia = math.max(
    220.0,
    layar.height - clearanceBawah - insetAtas - 28,
  );
  var tinggi = layar.height * 0.40;
  if (tinggi > 300) tinggi = 300;
  if (tinggi > tinggiMaksTersedia) tinggi = tinggiMaksTersedia;
  if (tinggi < 200) tinggi = 200;
  return Size(lebar, tinggi);
}

/// Skala isi popup mengikuti lebar jendela (acuan 380dp Kotlin), jadi
/// teks/bubble/avatar/kolom tulis ikut mengecil, bukan hanya jendelanya.
double skalaIsiPopupChat(double lebarJendela) =>
    (lebarJendela / 380).clamp(0.6, 0.8);

/// Clearance bawah popup yang dinamis terhadap mini player.
///
/// [dasar] adalah ruang navbar; mini player (176×99 + padding 8×2 = 115)
/// menambah clearance hanya bila sedang tampil, berada di sisi kanan
/// yang sama dengan popup ([fraksiX] ≥ 0,5), dan belum diseret jauh ke
/// kiri. Mini yang diseret ke atas ([geserMini] dy negatif) menaikkan
/// clearance sebesar geserannya.
double clearancePopupChat({
  required double dasar,
  required bool miniTampil,
  required Offset geserMini,
  required double fraksiX,
}) {
  if (!miniTampil || fraksiX < 0.5 || geserMini.dx <= -252) return dasar;
  return dasar + math.max(0.0, 115 - geserMini.dy);
}

/// Popup chat mengambang Premium — port `FloatingChatPopupOverlay`
/// Kotlin. Hanya aktif bila pengguna mengaktifkan sakelar "Popup chat"
/// di Pengaturan Chat Manager (khusus Premium/admin/Developer).
///
/// - Gelembung bisa digeser, menempel (snap) ke tepi kiri/kanan saat
///   dilepas; tekan lama menyembunyikannya ke tab tepi.
/// - Ketuk gelembung membuka jendela kecil 220–252×200–300 berisi Chat
///   Manager tertanam (Global/DM tetap di dalam jendela), isinya
///   diperkecil mengikuti lebar jendela.
/// - Jendela diseret lewat gagang di atasnya dan ikut snap ke tepi.
/// - Posisi gelembung+jendela diingat persisten sebagai fraksi ruang
///   geraknya, jadi bertahan sesudah aplikasi dibuka ulang/rotasi.
/// - Auto-hide: ikon 8 detik, jendela 30 detik tanpa sentuhan
///   (keyboard terbuka menahan jendela).
/// - Clearance bawah mengikuti navbar + mini player yang sedang tampil.
class FloatingChatButton extends StatefulWidget {
  const FloatingChatButton({
    super.key,
    required this.bottom,
    this.miniTampil = false,
    this.geserMini = Offset.zero,
  });

  /// Ruang bawah dasar (navbar + inset), tanpa mini player.
  final double bottom;
  final bool miniTampil;
  final Offset geserMini;

  @override
  State<FloatingChatButton> createState() => _FloatingChatButtonState();
}

class _FloatingChatButtonState extends State<FloatingChatButton>
    with WidgetsBindingObserver {
  static const _ukuranGelembung = 48.0;
  static const _margin = 12.0;

  Timer? _timerUnread;
  Timer? _timerAuto;
  int _unread = 0;
  bool _loadingUnread = false;
  bool _terbuka = false;
  bool _menyeret = false;
  Offset _fraksiIkon = const Offset(1, 1);
  Offset _fraksiJendela = const Offset(1, 1);

  /// Perbesaran jendela pilihan pengguna; jendela dan isinya ikut bersama.
  double _zoom = 1;
  static const _kunciZoom = 'chat_popup_zoom';
  String? _uid;
  String _tandaTerakhir = '';
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final app = context.read<AppState>();
    _uid = app.user?.id;
    _muatFraksi(app);
    _zoom = (app.preferences.getDouble(_kunciZoom) ?? 1).clamp(.65, 1.25);
    _refreshUnread();
    _timerUnread = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _refreshUnread(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _jadwalkanAuto();
    });
  }

  void _muatFraksi(AppState app) {
    final ikon = app.posisiFraksiPopupChat(jendela: false);
    if (ikon != null) _fraksiIkon = Offset(ikon.x, ikon.y);
    final jendela = app.posisiFraksiPopupChat(jendela: true);
    if (jendela != null) _fraksiJendela = Offset(jendela.x, jendela.y);
  }

  @override
  @override
  void didChangeMetrics() {
    // Keyboard buka/tutup mengubah metrik View; jadwal auto-hide
    // disesuaikan (terbuka = tahan, tutup = hitung lagi).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _jadwalkanAuto();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timerUnread?.cancel();
    _timerAuto?.cancel();
    super.dispose();
  }

  Future<void> _refreshUnread() async {
    if (_loadingUnread || !mounted) return;
    final app = context.read<AppState>();
    if (app.user == null || !app.chatPopupAktif) {
      if (mounted && _unread != 0) setState(() => _unread = 0);
      return;
    }
    _loadingUnread = true;
    try {
      final n = await app.cloud.chatUnread();
      if (mounted) setState(() => _unread = n);
    } catch (_) {
      // Lencana hanya pelengkap; jangan ganggu layar.
    } finally {
      _loadingUnread = false;
    }
  }

  // Dari View, bukan MediaQuery: Scaffold menghapus viewInsets bawah
  // dari MediaQuery body-nya (resizeToAvoidBottomInset), jadi keyboard
  // tidak terlihat dari sini lewat MediaQuery.
  bool get _keyboardTerbuka =>
      mounted && View.of(context).viewInsets.bottom > 0;

  /// (Ulang)jadwalkan auto-hide sesuai keadaan sekarang. Setiap
  /// sentuhan pada gelembung/tab/jendela memanggil ini lagi.
  void _jadwalkanAuto() {
    _timerAuto?.cancel();
    _timerAuto = null;
    if (!mounted) return;
    final app = context.read<AppState>();
    if (app.user == null || !app.chatPopupAktif) return;
    if (_terbuka) {
      if (_keyboardTerbuka) return;
      _timerAuto = Timer(jedaJendelaPopupOtomatis, () {
        if (!mounted) return;
        setState(() => _terbuka = false);
        unawaited(_refreshUnread());
        // Sesudah jendela menutup sendiri, ikon ikut menyingkir 8 detik
        // kemudian (urutan yang sama dengan Kotlin).
        _jadwalkanAuto();
      });
    } else if (!app.chatIkonDisembunyikan) {
      _timerAuto = Timer(jedaIkonPopupOtomatis, () {
        if (mounted) {
          unawaited(context.read<AppState>().setChatIkonDisembunyikan(true));
        }
      });
    }
  }

  void _sentuh() => _jadwalkanAuto();

  void _buka() {
    setState(() => _terbuka = true);
    _jadwalkanAuto();
  }

  void _tutup() {
    if (!_terbuka) return;
    setState(() => _terbuka = false);
    unawaited(_refreshUnread());
    _jadwalkanAuto();
  }

  Future<void> _tampilkanIkon() async {
    await context.read<AppState>().setChatIkonDisembunyikan(false);
    if (mounted) _jadwalkanAuto();
  }

  void _geserIkon(Offset delta, Size ruang) {
    setState(() {
      _menyeret = true;
      _fraksiIkon = Offset(
        (_fraksiIkon.dx + (ruang.width > 0 ? delta.dx / ruang.width : 0)).clamp(
          0.0,
          1.0,
        ),
        (_fraksiIkon.dy + (ruang.height > 0 ? delta.dy / ruang.height : 0))
            .clamp(0.0, 1.0),
      );
    });
    _sentuh();
  }

  void _lepasIkon() {
    setState(() {
      _menyeret = false;
      _fraksiIkon = Offset(_fraksiIkon.dx < 0.5 ? 0 : 1, _fraksiIkon.dy);
    });
    unawaited(
      context.read<AppState>().simpanPosisiFraksiPopupChat(
        jendela: false,
        x: _fraksiIkon.dx,
        y: _fraksiIkon.dy,
      ),
    );
    _sentuh();
  }

  void _geserJendela(Offset delta, Size ruang) {
    setState(() {
      _menyeret = true;
      _fraksiJendela = Offset(
        (_fraksiJendela.dx + (ruang.width > 0 ? delta.dx / ruang.width : 0))
            .clamp(0.0, 1.0),
        (_fraksiJendela.dy + (ruang.height > 0 ? delta.dy / ruang.height : 0))
            .clamp(0.0, 1.0),
      );
    });
    _sentuh();
  }

  void _lepasJendela() {
    setState(() {
      _menyeret = false;
      _fraksiJendela = Offset(
        _fraksiJendela.dx < 0.5 ? 0 : 1,
        _fraksiJendela.dy,
      );
    });
    unawaited(
      context.read<AppState>().simpanPosisiFraksiPopupChat(
        jendela: true,
        x: _fraksiJendela.dx,
        y: _fraksiJendela.dy,
      ),
    );
    _sentuh();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final aktif = app.user != null && app.chatPopupAktif;
    final keyboard = View.of(context).viewInsets.bottom > 0;
    // Perubahan keadaan dari luar (sakelar, ganti akun, keyboard,
    // ikon disembunyikan/dimunculkan) menjadwal ulang auto-hide dan
    // memuat ulang posisi tersimpan akun yang baru.
    final tanda =
        '${app.user?.id}|$aktif|${app.chatIkonDisembunyikan}|$keyboard';
    if (tanda != _tandaTerakhir) {
      _tandaTerakhir = tanda;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_uid != app.user?.id) {
          _uid = app.user?.id;
          setState(() {
            _terbuka = false;
            _fraksiIkon = const Offset(1, 1);
            _fraksiJendela = const Offset(1, 1);
            _muatFraksi(app);
          });
        }
        if (!aktif && _terbuka) setState(() => _terbuka = false);
        _jadwalkanAuto();
        unawaited(_refreshUnread());
      });
    }
    if (!aktif) return const SizedBox.shrink();

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final layar = Size(constraints.maxWidth, constraints.maxHeight);
          return Stack(
            children: [
              if (_terbuka) ..._jendela(context, layar),
              if (!_terbuka && app.chatIkonDisembunyikan) _tab(context, layar),
              if (!_terbuka && !app.chatIkonDisembunyikan)
                _gelembung(context, layar),
            ],
          );
        },
      ),
    );
  }

  double _clearance(double fraksiX) => clearancePopupChat(
    dasar: widget.bottom,
    miniTampil: widget.miniTampil,
    geserMini: widget.geserMini,
    fraksiX: fraksiX,
  );

  Widget _gelembung(BuildContext context, Size layar) {
    final clearance = _clearance(_fraksiIkon.dx);
    final ruang = Size(
      math.max(0, layar.width - _margin * 2 - _ukuranGelembung),
      math.max(0, layar.height - clearance - 10 - 8 - _ukuranGelembung),
    );
    return AnimatedPositioned(
      duration: _menyeret ? Duration.zero : K.motion,
      curve: Curves.easeOut,
      left: _margin + _fraksiIkon.dx * ruang.width,
      top: 8 + _fraksiIkon.dy * ruang.height,
      child: Semantics(
        button: true,
        label: _unread > 0 ? 'Popup chat, $_unread belum dibaca' : 'Popup chat',
        child: GestureDetector(
          key: const Key('gelembung-popup-chat'),
          onTap: _buka,
          onLongPress: () {
            _timerAuto?.cancel();
            unawaited(context.read<AppState>().setChatIkonDisembunyikan(true));
          },
          onPanUpdate: (d) => _geserIkon(d.delta, ruang),
          onPanEnd: (_) => _lepasIkon(),
          onPanCancel: _lepasIkon,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: _ukuranGelembung,
                height: _ukuranGelembung,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: K.sheetSurface,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .35),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Icon(
                  KyoraIcons.chatBubble,
                  color: K.text,
                  size: K.ikonAksi,
                ),
              ),
              if (_unread > 0)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 19),
                    height: 19,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: K.rose,
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      _unread > 99 ? '99+' : '$_unread',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, Size layar) {
    final diKiri = _fraksiIkon.dx < 0.5;
    final clearance = _clearance(_fraksiIkon.dx);
    final ruangTinggi = math.max(
      0.0,
      layar.height - clearance - 10 - 8 - _ukuranGelembung,
    );
    final double atas = (8 + _fraksiIkon.dy * ruangTinggi - 3).clamp(
      0.0,
      math.max(0.0, layar.height - 54),
    );
    return Positioned(
      left: diKiri ? 0.0 : null,
      right: diKiri ? null : 0.0,
      top: atas,
      child: Semantics(
        button: true,
        label: 'Tampilkan popup chat',
        child: GestureDetector(
          key: const Key('tab-popup-chat'),
          onTap: () => unawaited(_tampilkanIkon()),
          child: Container(
            width: 26,
            height: 54,
            decoration: BoxDecoration(
              color: K.sheetSurface,
              borderRadius: diKiri
                  ? const BorderRadius.horizontal(right: Radius.circular(16))
                  : const BorderRadius.horizontal(left: Radius.circular(16)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .30),
                  blurRadius: 10,
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.rotate(
                  angle: diKiri ? math.pi : 0,
                  child: Icon(
                    KyoraIcons.arrowBack,
                    color: K.text,
                    size: K.ikonKecil,
                  ),
                ),
                if (_unread > 0)
                  Positioned(
                    top: 6,
                    right: diKiri ? null : 4,
                    left: diKiri ? 4 : null,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: K.rose,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _simpanZoom() {
    setState(() => _menyeret = false);
    unawaited(
      context.read<AppState>().preferences.setDouble(_kunciZoom, _zoom),
    );
    _sentuh();
  }

  List<Widget> _jendela(BuildContext context, Size layar) {
    final clearance = _clearance(_fraksiJendela.dx);
    final dasar = ukuranJendelaPopupChat(layar, clearanceBawah: clearance);
    // Satu faktor untuk lebar, tinggi, dan isi, dibatasi ruang layar.
    final zoom = math.min(
      _zoom,
      math.min(
        (layar.width - _margin * 2) / dasar.width,
        math.max(1.0, (layar.height - clearance - 28) / dasar.height),
      ),
    );
    final ukuran = dasar * zoom;
    final diKiri = _fraksiJendela.dx < .5;
    final ruang = Size(
      math.max(0, layar.width - _margin * 2 - ukuran.width),
      math.max(0, layar.height - clearance - 10 - 8 - ukuran.height),
    );
    final skala = skalaIsiPopupChat(dasar.width) * zoom;
    // Border 1px tiap sisi mengurangi ruang isi jendela.
    final isiLebar = ukuran.width - 2;
    final isiTinggi = ukuran.height - 18 - 2;
    final logis = Size(isiLebar / skala, isiTinggi / skala);
    final mq = MediaQuery.of(context);
    return [
      Positioned.fill(
        child: GestureDetector(
          key: const Key('latar-popup-chat'),
          behavior: HitTestBehavior.opaque,
          onTap: _tutup,
          child: Container(color: Colors.black.withValues(alpha: .16)),
        ),
      ),
      AnimatedPositioned(
        duration: _menyeret ? Duration.zero : K.motion,
        curve: Curves.easeOut,
        left: _margin + _fraksiJendela.dx * ruang.width,
        top: 8 + _fraksiJendela.dy * ruang.height,
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            final navigator = _navigatorKey.currentState;
            if (navigator != null && navigator.canPop()) {
              navigator.pop();
            } else {
              _tutup();
            }
          },
          child: Listener(
            onPointerDown: (_) => _sentuh(),
            child: Container(
              key: const Key('jendela-popup-chat'),
              width: ukuran.width,
              height: ukuran.height,
              decoration: BoxDecoration(
                color: K.sheetSurface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withValues(alpha: .14)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .45),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  // Gagang tengah memindahkan jendela; sudut dalam
                  // diseret untuk mengubah ukuran.
                  Stack(
                    children: [
                      GestureDetector(
                        key: const Key('gagang-popup-chat'),
                        behavior: HitTestBehavior.opaque,
                        onPanUpdate: (d) => _geserJendela(d.delta, ruang),
                        onPanEnd: (_) => _lepasJendela(),
                        onPanCancel: _lepasJendela,
                        child: SizedBox(
                          width: isiLebar,
                          height: 18,
                          child: Center(
                            child: Container(
                              width: 34,
                              height: 4,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .32),
                                borderRadius: BorderRadius.circular(50),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: diKiri ? null : 0,
                        right: diKiri ? 0 : null,
                        top: 0,
                        child: GestureDetector(
                          key: const Key('ukuran-popup-chat'),
                          behavior: HitTestBehavior.opaque,
                          onPanUpdate: (d) {
                            final luar =
                                (diKiri ? d.delta.dx : -d.delta.dx) -
                                d.delta.dy;
                            setState(() {
                              _menyeret = true;
                              _zoom = (zoom + luar / dasar.width).clamp(
                                .65,
                                1.25,
                              );
                            });
                            _sentuh();
                          },
                          onPanEnd: (_) => _simpanZoom(),
                          onPanCancel: _simpanZoom,
                          child: const SizedBox(
                            width: 40,
                            height: 18,
                            child: Icon(
                              Icons.open_in_full_rounded,
                              size: 13,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    width: isiLebar,
                    height: isiTinggi,
                    // OverflowBox melepas batas lebar jendela supaya isi
                    // benar-benar disusun seukuran [logis] sebelum
                    // diperkecil. Letaknya di luar Transform agar sentuhan
                    // di seluruh jendela tetap diteruskan.
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        minWidth: logis.width,
                        maxWidth: logis.width,
                        minHeight: logis.height,
                        maxHeight: logis.height,
                        child: Transform.scale(
                          scale: skala,
                          alignment: Alignment.topLeft,
                          child: MediaQuery(
                            data: mq.copyWith(
                              size: logis,
                              padding: EdgeInsets.zero,
                              viewPadding: EdgeInsets.zero,
                              viewInsets: EdgeInsets.zero,
                              textScaler: TextScaler.linear(
                                mq.textScaler.scale(1).clamp(0.5, 1.0),
                              ),
                            ),
                            child: KyoraDimensScope(
                              dimens: KyoraDimens.hitung(logis.width),
                              child: Navigator(
                                key: _navigatorKey,
                                onGenerateRoute: (_) => MaterialPageRoute<void>(
                                  builder: (_) => ChatManagerScreen(
                                    embedded: true,
                                    onClose: _tutup,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }
}
