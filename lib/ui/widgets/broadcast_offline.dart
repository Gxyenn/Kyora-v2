import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/system_controls.dart';
import '../../data/extra_models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'common.dart';

/// Popup pengumuman resmi dari pemilik aplikasi (port `BroadcastDialog.kt`).
Future<void> showBroadcastDialog(
  BuildContext context,
  BroadcastInfo popup, {
  required VoidCallback onDismiss,
}) async {
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Pengumuman',
    barrierColor: Colors.black.withValues(alpha: .6),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (d, _, _) => Center(
      child: Material(
        color: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
            decoration: BoxDecoration(
              color: K.sheetSurface,
              borderRadius: BorderRadius.circular(K.radiusPopup),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Center(child: KyoraDragHandle()),
                  Align(
                    alignment: Alignment.centerRight,
                    child: KyoraTombolTutup(onTap: () => Navigator.pop(d)),
                  ),
                  const SizedBox(height: 6),
                  if (popup.imageUrl.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 200),
                        child: Poster(popup.imageUrl, width: double.infinity),
                      ),
                    )
                  else
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        gradient: K.primaryBrush,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        popup.icon == 'update'
                            ? KyoraIcons.newReleases
                            : popup.icon == 'link'
                            ? KyoraIcons.openInNew
                            : KyoraIcons.campaign,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  if (popup.title.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      popup.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                  if (popup.message.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      popup.message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: K.muted,
                        fontSize: 12.5,
                        height: 1.55,
                      ),
                    ),
                  ],
                  if (popup.link.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    KyoraTombol(
                      label: popup.linkLabel.isNotEmpty
                          ? popup.linkLabel
                          : 'Buka tautan',
                      ikon: KyoraIcons.openInNew,
                      jenis: KyoraJenisTombol.sekunder,
                      lebarPenuh: true,
                      onTap: () {
                        unawaited(SystemControls.openUrl(popup.link));
                        Navigator.pop(d);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (_, anim, _, child) {
      final curve = Curves.easeOutCubic.transform(anim.value);
      return Opacity(
        opacity: anim.value,
        child: Transform.scale(scale: 0.92 + 0.08 * curve, child: child),
      );
    },
  );
  // Semua cara menutup (tombol, tautan, ketuk luar, tombol kembali)
  // menandai broadcast sudah ditampilkan, cermin Kotlin.
  onDismiss();
}

/// Banner ringkas satu baris saat koneksi terputus (port `OfflineBanner.kt`).
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({
    super.key,
    required this.jumlahSiap,
    required this.onOpenDownloads,
    required this.onDismiss,
  });

  final int jumlahSiap;
  final VoidCallback onOpenDownloads, onDismiss;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
    child: KyoraBannerRingkas(
      ikon: KyoraIcons.cloudOff,
      judul: 'Koneksi terputus',
      pesan: jumlahSiap > 0
          ? '$jumlahSiap episode siap ditonton luring'
          : 'Buka Unduhan untuk menonton luring',
      onTap: onOpenDownloads,
      onTutup: onDismiss,
      aksi: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: K.pilihanBrush,
          borderRadius: BorderRadius.circular(50),
        ),
        child: Text(
          'Unduhan',
          style: TextStyle(
            color: K.tagTeks,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}

/// Jumlah halaman yang bisa dipakai luring sedang terbuka (Unduhan /
/// pemutar unduhan). Popup offline tidak menutupi halaman-halaman ini,
/// cermin `diHalamanLuring` Kotlin.
final ValueNotifier<int> halamanLuringAktif = ValueNotifier<int>(0);

/// Keadaan offline terkonfirmasi (2x cek gagal) dari gerbang utama.
/// Halaman Unduhan membacanya untuk mengunci jalan keluar selama offline.
final ValueNotifier<bool> koneksiOffline = ValueNotifier<bool>(false);

/// Penanda halaman luring: membungkus isi Unduhan/pemutar unduhan.
class PenandaHalamanLuring extends StatefulWidget {
  const PenandaHalamanLuring({super.key, required this.child});
  final Widget child;
  @override
  State<PenandaHalamanLuring> createState() => _PenandaHalamanLuringState();
}

class _PenandaHalamanLuringState extends State<PenandaHalamanLuring> {
  @override
  void initState() {
    super.initState();
    halamanLuringAktif.value++;
  }

  @override
  void dispose() {
    halamanLuringAktif.value--;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Popup modal saat aplikasi offline (port `OfflinePopup.kt`).
Future<void> showOfflinePopup(
  BuildContext context, {
  required bool saatBuka,
  required int jumlahSiap,
  bool bisaUnduhan = true,
  required VoidCallback onOpenDownloads,
  required VoidCallback onOnline,
}) => Navigator.of(context).push<void>(
  rutePopupOffline(
    context: context,
    saatBuka: saatBuka,
    jumlahSiap: jumlahSiap,
    bisaUnduhan: bisaUnduhan,
    onOpenDownloads: onOpenDownloads,
    onOnline: onOnline,
  ),
);

/// Rute popup offline sebagai objek, supaya gerbang bisa melepas rute
/// ini secara spesifik (mis. koneksi pulih) tanpa menutup rute lain.
Route<void> rutePopupOffline({
  required BuildContext context,
  required bool saatBuka,
  required int jumlahSiap,
  bool bisaUnduhan = true,
  required VoidCallback onOpenDownloads,
  required VoidCallback onOnline,
}) => DialogRoute<void>(
  context: context,
  barrierDismissible: false,
  barrierLabel: 'Offline',
  builder: (d) => _OfflinePopupBody(
    saatBuka: saatBuka,
    jumlahSiap: jumlahSiap,
    bisaUnduhan: bisaUnduhan,
    onOpenDownloads: () {
      Navigator.pop(d);
      onOpenDownloads();
    },
    onOnline: () {
      Navigator.pop(d);
      onOnline();
    },
  ),
);

class _OfflinePopupBody extends StatefulWidget {
  const _OfflinePopupBody({
    required this.saatBuka,
    required this.jumlahSiap,
    required this.bisaUnduhan,
    required this.onOpenDownloads,
    required this.onOnline,
  });
  final bool saatBuka;
  final int jumlahSiap;
  final bool bisaUnduhan;
  final VoidCallback onOpenDownloads, onOnline;

  @override
  State<_OfflinePopupBody> createState() => _OfflinePopupBodyState();
}

class _OfflinePopupBodyState extends State<_OfflinePopupBody> {
  bool _checking = false, _failed = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Koneksi pulih sendiri: popup menutup tanpa pengguna menekan apa pun.
    _timer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (_checking) return;
      if (await cekKoneksiInternet() && mounted) widget.onOnline();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _retry() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _failed = false;
    });
    final jeda = Future<void>.delayed(const Duration(milliseconds: 700));
    final ok = await cekKoneksiInternet();
    await jeda;
    if (!mounted) return;
    if (ok) {
      widget.onOnline();
    } else {
      setState(() {
        _checking = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: K.sheetSurface,
    surfaceTintColor: Colors.transparent,
    insetPadding: const EdgeInsets.all(24),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(K.radiusPopup),
    ),
    child: PopScope(
      canPop: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Center(child: KyoraDragHandle()),
            const SizedBox(height: 6),
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: K.primaryBrush,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                KyoraIcons.cloudOff,
                color: Colors.white,
                size: 30,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.saatBuka ? 'Tidak ada internet' : 'Koneksi terputus',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: K.text,
                fontSize: 17.5,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              !widget.bisaUnduhan
                  ? 'Hubungkan ke internet untuk melanjutkan.'
                  : widget.jumlahSiap > 0
                  ? 'Kamu tetap bisa menonton ${widget.jumlahSiap} episode unduhan secara luring.'
                  : 'Hubungkan ke internet atau buka halaman Unduhan.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: K.muted,
                fontSize: 12.5,
                height: 1.45,
              ),
            ),
            if (_failed) ...[
              const SizedBox(height: 8),
              const Text(
                'Masih belum terhubung ke internet.',
                style: TextStyle(color: K.rose, fontSize: 11.5),
              ),
            ],
            const SizedBox(height: 18),
            if (widget.bisaUnduhan) ...[
              KyoraTombol(
                label: 'Buka Unduhan',
                ikon: KyoraIcons.download,
                lebarPenuh: true,
                onTap: widget.onOpenDownloads,
              ),
              const SizedBox(height: 8),
            ],
            KyoraTombol(
              label: 'Coba lagi',
              ikon: KyoraIcons.refresh,
              jenis: KyoraJenisTombol.sekunder,
              lebarPenuh: true,
              memuat: _checking,
              onTap: _checking ? null : _retry,
            ),
          ],
        ),
      ),
    ),
  );
}

/// Cek cepat konektivitas internet tanpa plugin eksternal.
Future<bool> cekKoneksiInternet() async {
  try {
    final res = await InternetAddress.lookup(
      'dns.google',
    ).timeout(const Duration(seconds: 3));
    return res.isNotEmpty && res.first.rawAddress.isNotEmpty;
  } catch (_) {
    return false;
  }
}
