import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/extra_models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'common.dart';

/// Popup pengumuman resmi dari pemilik aplikasi (port `BroadcastDialog.kt`).
Future<void> showBroadcastDialog(
  BuildContext context,
  BroadcastInfo popup, {
  required VoidCallback onDismiss,
}) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Pengumuman',
  barrierColor: Colors.black.withValues(alpha: .65),
  transitionDuration: const Duration(milliseconds: 240),
  pageBuilder: (d, _, _) => Center(
    child: Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 22),
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: K.sheetSurface,
            borderRadius: BorderRadius.circular(26),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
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
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(d);
                      onDismiss();
                    },
                    child: const Text('Mengerti'),
                  ),
                ),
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
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onOpenDownloads,
    child: Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      padding: const EdgeInsets.fromLTRB(11, 9, 8, 9),
      decoration: BoxDecoration(
        color: K.sheetSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              gradient: K.primaryBrush,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              KyoraIcons.cloudOff,
              color: Colors.white,
              size: 15,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Koneksi terputus',
                  style: TextStyle(
                    color: K.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  jumlahSiap > 0
                      ? '$jumlahSiap episode siap ditonton luring'
                      : 'Buka Unduhan untuk menonton luring',
                  style: const TextStyle(color: K.muted, fontSize: 10.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: K.accent.withValues(alpha: .22),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Unduhan',
              style: TextStyle(
                color: K.accent,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            onPressed: onDismiss,
            icon: const Icon(KyoraIcons.close, color: K.muted, size: 16),
          ),
        ],
      ),
    ),
  );
}

/// Popup modal saat aplikasi offline (port `OfflinePopup.kt`).
Future<void> showOfflinePopup(
  BuildContext context, {
  required bool saatBuka,
  required int jumlahSiap,
  required VoidCallback onOpenDownloads,
  required VoidCallback onOnline,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (d) => _OfflinePopupBody(
    saatBuka: saatBuka,
    jumlahSiap: jumlahSiap,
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
    required this.onOpenDownloads,
    required this.onOnline,
  });
  final bool saatBuka;
  final int jumlahSiap;
  final VoidCallback onOpenDownloads, onOnline;

  @override
  State<_OfflinePopupBody> createState() => _OfflinePopupBodyState();
}

class _OfflinePopupBodyState extends State<_OfflinePopupBody> {
  bool _checking = false, _failed = false;

  Future<void> _retry() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _failed = false;
    });
    final ok = await cekKoneksiInternet();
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
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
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
            widget.jumlahSiap > 0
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
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _checking ? null : _retry,
              child: Text(_checking ? 'Memeriksa…' : 'Coba lagi'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: widget.onOpenDownloads,
              icon: const Icon(KyoraIcons.download, size: 17),
              label: const Text('Buka Unduhan'),
            ),
          ),
        ],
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
