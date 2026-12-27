import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../core/system_controls.dart';
import '../../state/app_state.dart';
import '../../state/kyroom_session.dart';
import '../kyora_icons.dart';
import '../screens/kyroom_screen.dart';
import '../theme.dart';

/// Lapisan Kyroom global di atas Navigator: halaman room penuh, atau
/// bilah kecil / mini player 196dp yang bisa diseret saat diperkecil.
/// Sesi dipegang [KyroomSession], bukan route (port tumpukan bawah +
/// `RuangKyroom`/`BilahKyroom`/`MiniPlayerKyroom` MainActivity Kotlin).
class KyroomOverlay extends StatefulWidget {
  const KyroomOverlay({super.key, required this.child, this.sesi});
  final Widget child;

  /// Suntikan untuk test; produksi memakai sesi global.
  final KyroomSession? sesi;

  @override
  State<KyroomOverlay> createState() => _KyroomOverlayState();
}

class _KyroomOverlayState extends State<KyroomOverlay>
    with WidgetsBindingObserver {
  final _kunciRuang = GlobalKey<RuangKyroomState>();
  int _nomorPesanTerakhir = 0;
  bool? _keepScreenTerakhir;

  KyroomSession get sesi => widget.sesi ?? KyroomSession.instance;

  @override
  void initState() {
    super.initState();
    sesi.pasangGateway(KyroomGatewayApp(context.read<AppState>()));
    sesi.addListener(_berubah);
    WidgetsBinding.instance.addObserver(this);
    SystemControls.pasangHandlerVisibilitas((keadaan) {
      sesi.tanganiVisibilitas(
        visible: keadaan['visible'] == true,
        inPip: keadaan['inPip'] == true,
        changingConfigurations: keadaan['changingConfigurations'] == true,
      );
    });
  }

  @override
  void dispose() {
    sesi.removeListener(_berubah);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Tombol kembali sistem: room penuh menanganinya sendiri
  /// (tutup chat / keluar layar besar / perkecil), selain itu route.
  @override
  Future<bool> didPopRoute() async {
    if (sesi.room != null && sesi.penuh) {
      return _kunciRuang.currentState?.tanganiKembali() ?? false;
    }
    return false;
  }

  void _berubah() {
    if (!mounted) return;
    // Keep-screen: halaman room penuh & mini player nobar menahan layar
    // (FLAG_KEEP_SCREEN_ON RuangKyroom Kotlin).
    final keep = sesi.room != null && (sesi.penuh || sesi.miniNobarAktif);
    if (_keepScreenTerakhir != keep) {
      _keepScreenTerakhir = keep;
      unawaited(SystemControls.setKeepScreenOn(keep));
    }
    if (sesi.nomorPesanSesaat != _nomorPesanTerakhir) {
      _nomorPesanTerakhir = sesi.nomorPesanSesaat;
      final pesan = sesi.pesanSesaat;
      if (pesan != null && pesan.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(pesan)));
          }
        });
      }
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final room = sesi.room;
    final media = MediaQuery.of(context);
    final bawah = media.padding.bottom + media.viewInsets.bottom + 86;
    return Stack(
      children: [
        widget.child,
        if (room != null && sesi.penuh)
          Positioned.fill(
            child: RuangKyroom(key: _kunciRuang, sesi: sesi),
          )
        else if (room != null && sesi.miniNobarAktif)
          Positioned(
            right: 12,
            bottom: bawah,
            child: _MiniPlayerKyroom(
              sesi: sesi,
              area: media.size,
              bawah: bawah,
            ),
          )
        else if (room != null)
          Positioned(
            left: 12,
            bottom: bawah - 8,
            child: _BilahKyroom(sesi: sesi, area: media.size, bawah: bawah - 8),
          ),
      ],
    );
  }
}

Widget _lencanaBelumDibaca(int jumlah, {double min = 18, double huruf = 10}) {
  if (jumlah <= 0) return const SizedBox.shrink();
  return Container(
    constraints: BoxConstraints(minWidth: min, minHeight: min),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    decoration: BoxDecoration(
      color: K.gold,
      borderRadius: BorderRadius.circular(99),
    ),
    alignment: Alignment.center,
    child: Text(
      jumlah > 99 ? '99+' : '$jumlah',
      style: TextStyle(
        color: const Color(0xFF241A00),
        fontSize: huruf,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}

/// Bilah kecil mode suara: ketuk kembali penuh, bisa diseret, keluar di kanan.
class _BilahKyroom extends StatefulWidget {
  const _BilahKyroom({
    required this.sesi,
    required this.area,
    required this.bawah,
  });
  final KyroomSession sesi;
  final Size area;
  final double bawah;

  @override
  State<_BilahKyroom> createState() => _BilahKyroomState();
}

class _BilahKyroomState extends State<_BilahKyroom> {
  final _kunci = GlobalKey();
  KyroomSession get sesi => widget.sesi;
  Size get area => widget.area;
  double get bawah => widget.bawah;

  @override
  Widget build(BuildContext context) {
    final room = sesi.room!;
    return Transform.translate(
      offset: sesi.geserBilah,
      child: GestureDetector(
        onTap: sesi.bukaPenuh,
        onPanUpdate: (d) {
          final box = _kunci.currentContext?.findRenderObject() as RenderBox?;
          final ukuran = box?.size ?? const Size(240, 44);
          final dasar = Offset(12, area.height - bawah - ukuran.height);
          sesi.geserBilah = clampGeserDalamLayar(
            sesi.geserBilah + d.delta,
            dasar: dasar,
            ukuran: ukuran,
            layar: area,
            atas: MediaQuery.paddingOf(context).top,
            bawah: MediaQuery.paddingOf(context).bottom,
          );
          sesi.geserBerubah();
        },
        child: Container(
          key: _kunci,
          constraints: const BoxConstraints(maxWidth: 260),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: K.sheetSurface,
            borderRadius: BorderRadius.circular(50),
            border: Border.all(color: K.hairline),
            boxShadow: const [
              BoxShadow(
                color: Colors.black54,
                blurRadius: 18,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  gradient: sesi.micHidup ? K.primaryBrush : null,
                  color: sesi.micHidup ? null : K.secondary,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  sesi.micHidup ? Icons.mic : Icons.mic_off,
                  color: sesi.micHidup ? Colors.white : K.muted,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  room.nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (sesi.belumDibaca > 0) ...[
                const SizedBox(width: 8),
                _lencanaBelumDibaca(sesi.belumDibaca),
              ],
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => sesi.keluar(),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: K.rose.withValues(alpha: .16),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(KyoraIcons.logout, color: K.rose, size: 18),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mini player nobar 196dp: video jalan terus, ketuk kembali penuh,
/// pengendali putar/jeda, non-host mode suara saja, bilah status bawah.
class _MiniPlayerKyroom extends StatelessWidget {
  const _MiniPlayerKyroom({
    required this.sesi,
    required this.area,
    required this.bawah,
  });
  final KyroomSession sesi;
  final Size area;
  final double bawah;

  @override
  Widget build(BuildContext context) {
    final room = sesi.room!;
    final p = sesi.pemutar!;
    final tinggiVideo = lebarMiniKyroom * 9 / 16;
    return Transform.translate(
      offset: sesi.geserMini,
      child: GestureDetector(
        onPanUpdate: (d) {
          final ukuran = Size(lebarMiniKyroom, tinggiVideo + 36);
          final dasar = Offset(
            area.width - 12 - ukuran.width,
            area.height - bawah - ukuran.height,
          );
          sesi.geserMini = clampGeserDalamLayar(
            sesi.geserMini + d.delta,
            dasar: dasar,
            ukuran: ukuran,
            layar: area,
            atas: MediaQuery.paddingOf(context).top,
            bawah: MediaQuery.paddingOf(context).bottom,
          );
          sesi.geserBerubah();
        },
        child: Container(
          width: lebarMiniKyroom,
          decoration: BoxDecoration(
            color: K.sheetSurface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: K.hairline),
            boxShadow: const [
              BoxShadow(
                color: Colors.black54,
                blurRadius: 20,
                offset: Offset(0, 7),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: sesi.bukaPenuh,
                child: SizedBox(
                  width: lebarMiniKyroom,
                  height: tinggiVideo,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: Colors.black,
                        child: p.controller == null
                            ? const SizedBox.shrink()
                            : FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: p.size.width > 0 ? p.size.width : 160,
                                  height: p.size.height > 0
                                      ? p.size.height
                                      : 90,
                                  child: VideoPlayer(p.controller!),
                                ),
                              ),
                      ),
                      if (!room.sayaHost)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: _TombolMiniKyroom(
                            ikon: KyoraIcons.volumeUp,
                            label: 'Suara saja',
                            ukuran: 26,
                            ikonUkuran: 14,
                            onTap: sesi.masukModeSuaraSaja,
                          ),
                        ),
                      if (room.sayaPengendali)
                        Positioned(
                          bottom: 6,
                          right: 6,
                          child: ListenableBuilder(
                            listenable: p.listenable,
                            builder: (_, _) => _TombolMiniKyroom(
                              ikon: sesi.inginMain
                                  ? KyoraIcons.pause
                                  : KyoraIcons.playArrow,
                              label: sesi.inginMain ? 'Jeda' : 'Putar',
                              ukuran: 28,
                              ikonUkuran: 16,
                              onTap: sesi.togglePutarNobar,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              GestureDetector(
                onTap: sesi.bukaPenuh,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          gradient: sesi.micHidup ? K.primaryBrush : null,
                          color: sesi.micHidup ? null : K.secondary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          sesi.micHidup ? Icons.mic : Icons.mic_off,
                          color: sesi.micHidup ? Colors.white : K.muted,
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          room.nama,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (sesi.belumDibaca > 0) ...[
                        _lencanaBelumDibaca(
                          sesi.belumDibaca,
                          min: 17,
                          huruf: 9.5,
                        ),
                        const SizedBox(width: 8),
                      ],
                      GestureDetector(
                        onTap: () => sesi.keluar(),
                        child: const Icon(
                          KyoraIcons.logout,
                          color: K.rose,
                          size: 17,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TombolMiniKyroom extends StatelessWidget {
  const _TombolMiniKyroom({
    required this.ikon,
    required this.label,
    required this.ukuran,
    required this.ikonUkuran,
    required this.onTap,
  });
  final IconData ikon;
  final String label;
  final double ukuran;
  final double ikonUkuran;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: ukuran,
        height: ukuran,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black.withValues(alpha: .55),
        ),
        child: Icon(ikon, color: Colors.white, size: ikonUkuran),
      ),
    ),
  );
}
