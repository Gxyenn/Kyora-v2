import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/cloud_api.dart';
import '../../data/media_upload.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'ikon_edit.dart';
import 'common.dart';

/// Panel stiker & GIF untuk chat: satu koleksi pribadi per akun (server
/// `/stiker`), GIF ikut di dalamnya. GIF yang dulu disimpan di perangkat
/// tetap ditampilkan di koleksi yang sama.
///
/// Bukan bottom sheet: panel ini duduk di bawah bar input menggantikan
/// area keyboard (`PanelBawahChat`). Mengirim tidak menutup panel.
class PanelStikerGif extends StatefulWidget {
  const PanelStikerGif({
    super.key,
    required this.onSend,
    required this.jenisUpload,
    this.tanpaGif = false,
    this.hanyaKoleksi = false,
  });
  final ValueChanged<String> onSend;
  final String jenisUpload;
  final bool tanpaGif;

  /// Hanya stiker/GIF milik akun, tanpa simpanan lama di perangkat.
  final bool hanyaKoleksi;

  @override
  State<PanelStikerGif> createState() => _PanelStikerGifState();
}

class _PanelStikerGifState extends State<PanelStikerGif> {
  List<String> _stiker = [];
  int _maks = 30;
  bool _loading = true, _uploading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStiker();
  }

  Future<void> _loadStiker() async {
    try {
      final (list, maks) = await context.read<AppState>().cloud.stikerDaftar();
      if (!mounted) return;
      setState(() {
        _stiker = list;
        _maks = maks;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _tambahStiker() async {
    if (_uploading) return;
    if (_stiker.length >= _maks) {
      message(
        context,
        AppFailure(
          'Koleksi stiker penuh (maks $_maks). Hapus stiker lama dulu.',
        ),
      );
      return;
    }
    // Tanpa maxWidth/maxHeight: pemilih yang me-resize akan membekukan
    // stiker GIF jadi gambar diam. Kompresi statis dilakukan di bawah.
    final pick = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (pick == null || !mounted) return;
    final bytes = await pick.readAsBytes();
    if (!mounted) return;
    final galat = galatLampiranChat(
      bytes: bytes,
      jenis: 'stiker',
      nama: pick.name,
    );
    if (widget.tanpaGif &&
        adalahGif(mime: pick.mimeType, nama: pick.name, bytes: bytes)) {
      message(context, const AppFailure('GIF tidak didukung di chat clan.'));
      return;
    }
    if (galat != null) {
      message(context, AppFailure(galat));
      return;
    }
    setState(() => _uploading = true);
    try {
      final (siap, mime) = await siapkanLampiran(bytes, 'stiker', pick.name);
      final cloud = context.read<AppState>().cloud;
      final url = await cloud.uploadMedia(siap, mime, 'stiker');
      try {
        await cloud.stikerTambah(url);
      } catch (_) {
        cloud.hapusDiLatar(url);
        rethrow;
      }
      await _loadStiker();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _hapusStiker(String url) async {
    final ok = await showKyoraDialog<bool>(
      context,
      judul: 'Hapus dari koleksi?',
      labelKonfirmasi: 'Hapus',
      bahaya: true,
    );
    if (ok != true || !mounted) return;
    final app = context.read<AppState>();
    try {
      if (_stiker.contains(url)) {
        await app.cloud.stikerHapus(url);
        await _loadStiker();
      }
      if (app.savedGifs.contains(url)) await app.removeGif(url);
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  void _kirim(String url) => widget.onSend(url);

  @override
  Widget build(BuildContext context) {
    final simpananLama = widget.tanpaGif || widget.hanyaKoleksi
        ? const <String>[]
        : context.watch<AppState>().savedGifs;
    final koleksi = <String>{..._stiker, ...simpananLama}.toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              const KyoraEditIcon(EditIkon.stiker, size: 30),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Stiker & GIF',
                      style: TextStyle(
                        color: K.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Tambah dari galeri · tahan untuk hapus',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: K.muted, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: K.accent.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  '${_stiker.length}/$_maks',
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _gridStiker(koleksi)),
      ],
    );
  }

  Widget _gridStiker(List<String> koleksi) {
    if (_loading && koleksi.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && koleksi.isEmpty) {
      return SingleChildScrollView(
        child: StatusPanel(title: _error!, onRetry: _loadStiker),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 84,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: koleksi.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _tambahStiker,
            child: Container(
              decoration: BoxDecoration(
                gradient: K.primaryBrush,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_uploading)
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  else
                    const Icon(KyoraIcons.plus, color: Colors.white, size: 24),
                  const SizedBox(height: 4),
                  const Text(
                    'Tambah',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        final url = koleksi[i - 1];
        return GestureDetector(
          onTap: () => _kirim(url),
          onLongPress: () => _hapusStiker(url),
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: K.kartuTipis,
              borderRadius: BorderRadius.circular(20),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              // Cache gambar persisten: grid stiker tampil seketika
              // pada pembukaan berikutnya, tidak unduh ulang.
              child: CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                memCacheWidth: mungkinBeranimasi(url) ? null : 252,
                placeholder: (_, _) => Container(color: K.elevated),
                errorWidget: (_, _, _) =>
                    const Icon(KyoraIcons.brokenImage, color: K.muted),
              ),
            ),
          ),
        );
      },
    );
  }

}

/// Lencana kecil "GIF" di sudut gelembung gambar/stiker beranimasi,
/// supaya GIF terlihat beda dari foto diam sebelum diketuk.
class LencanaGif extends StatelessWidget {
  const LencanaGif({super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .55),
      borderRadius: BorderRadius.circular(50),
    ),
    child: const Text(
      'GIF',
      style: TextStyle(
        color: Colors.white,
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: .6,
      ),
    ),
  );
}

/// Kunci pembanding dua URL stiker: UUID media server bila ada, selain itu
/// URL utuh.
String _kunciStiker(String url) =>
    RegExp(
      r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
    ).firstMatch(url)?.group(0)?.toLowerCase() ??
    url.trim();

/// Popup kecil saat stiker terkirim diketuk (global/DM/pengumuman/clan):
/// gambar, tombol simpan ke koleksi pribadi (`POST /stiker`, idempoten),
/// tanda "Tersimpan" bila sudah ada, dan tombol tutup.
Future<void> tampilkanPopupStiker(BuildContext context, String url) async {
  if (url.trim().isEmpty) return;
  await showDialogHalus<void>(
    context: context,
    builder: (_) =>
        _PopupStiker(url: url, cloud: context.read<AppState>().cloud),
  );
}

class _PopupStiker extends StatefulWidget {
  const _PopupStiker({required this.url, required this.cloud});
  final String url;
  final CloudApi cloud;

  @override
  State<_PopupStiker> createState() => _PopupStikerState();
}

class _PopupStikerState extends State<_PopupStiker> {
  bool _menyimpan = false, _tersimpan = false;

  @override
  void initState() {
    super.initState();
    _cek();
  }

  Future<void> _cek() async {
    final kunci = _kunciStiker(widget.url);
    bool ada(List<String> list) => list.any((u) => _kunciStiker(u) == kunci);
    try {
      // Cache dulu supaya tanda tersimpan langsung tampil, lalu
      // verifikasi segar dari server (cache disk bisa tertinggal
      // bila stiker disimpan dari perangkat/sesi lain).
      final (cache, _) = await widget.cloud.stikerDaftar();
      if (mounted && ada(cache)) setState(() => _tersimpan = true);
      final (segar, _) = await widget.cloud.stikerDaftar(segar: true);
      // Jangan batalkan tanda tersimpan yang baru saja dibuat tombol
      // simpan hanya karena daftar segar belum memuatnya.
      if (mounted && !_menyimpan && ada(segar)) {
        setState(() => _tersimpan = true);
      }
    } catch (_) {
      // Tanda hanya pelengkap; menyimpan ulang tetap aman.
    }
  }

  Future<void> _simpan() async {
    setState(() => _menyimpan = true);
    try {
      await widget.cloud.stikerTambah(widget.url);
      if (mounted) setState(() => _tersimpan = true);
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.transparent,
    insetPadding: const EdgeInsets.all(32),
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: .85, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 280),
      curve: Curves.easeOutBack,
      builder: (context, skala, anak) =>
          Transform.scale(scale: skala, child: anak),
      child: Container(
        width: 280,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: K.sheetSurface,
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: K.accent.withValues(alpha: .28),
              blurRadius: 36,
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                children: [
                  Container(
                    height: 210,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: RadialGradient(
                        colors: [
                          K.accent.withValues(alpha: .34),
                          K.accent.withValues(alpha: .05),
                        ],
                      ),
                    ),
                    padding: const EdgeInsets.all(22),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: CachedNetworkImage(
                        imageUrl: resolveMediaUrl(widget.url),
                        fit: BoxFit.contain,
                        memCacheWidth: mungkinBeranimasi(widget.url)
                            ? null
                            : 660,
                        errorWidget: (_, _, _) => const Center(
                          child: Icon(KyoraIcons.brokenImage, color: K.muted),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.pop(context),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black.withValues(alpha: .35),
                      ),
                      icon: const Icon(
                        KyoraIcons.close,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _tersimpan
                    ? 'Sudah ada di koleksimu'
                    : 'Simpan ke koleksi stikermu?',
                textAlign: TextAlign.center,
                style: const TextStyle(color: K.muted, fontSize: 12),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: _tersimpan ? null : K.primaryBrush,
                    color: _tersimpan
                        ? K.success.withValues(alpha: .18)
                        : null,
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(50),
                      onTap: _menyimpan || _tersimpan ? null : _simpan,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (_menyimpan)
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          else if (_tersimpan)
                            const Icon(
                              KyoraIcons.bookmark,
                              size: 19,
                              color: K.success,
                            )
                          else
                            const KyoraEditIcon(EditIkon.simpan, size: 22),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              _tersimpan
                                  ? 'Tersimpan di koleksi'
                                  : 'Simpan ke koleksi',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _tersimpan ? K.success : Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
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
  );
}

/// Kartu polling dengan bilah persentase setelah memilih.
class PollCard extends StatelessWidget {
  const PollCard({
    super.key,
    required this.poll,
    required this.hasil,
    required this.onVote,
  });
  final ChatPoll poll;
  final HasilPoll? hasil;
  final ValueChanged<int> onVote;

  @override
  Widget build(BuildContext context) {
    final counts = poll.options
        .asMap()
        .entries
        .map(
          (e) => hasil?.counts.length != null && e.key < hasil!.counts.length
              ? hasil!.counts[e.key]
              : 0,
        )
        .toList();
    final total = counts.fold<int>(0, (a, b) => a + b);
    final mine = hasil?.mine ?? -1;
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: K.elevated,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            poll.question,
            style: const TextStyle(
              color: K.text,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < poll.options.length; i++) ...[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onVote(i),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: mine == i
                      ? K.accent.withValues(alpha: .22)
                      : Colors.white.withValues(alpha: .06),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            poll.options[i],
                            style: TextStyle(
                              color: K.text,
                              fontSize: 12.5,
                              fontWeight: mine == i
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                        if (mine >= 0)
                          Text(
                            total == 0
                                ? '0%'
                                : '${((counts[i] * 100) / total).round()}%',
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                    if (mine >= 0) ...[
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(50),
                        child: LinearProgressIndicator(
                          value: total == 0 ? 0 : counts[i] / total,
                          minHeight: 4,
                          backgroundColor: Colors.white12,
                          color: K.accent,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          Text(
            total == 0
                ? 'Pilih salah satu jawaban'
                : '$total suara · ketuk untuk mengganti pilihan',
            style: const TextStyle(color: K.muted, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

/// Dialog membuat polling (2–6 pilihan).
class PollDialog extends StatefulWidget {
  const PollDialog({super.key});
  @override
  State<PollDialog> createState() => _PollDialogState();
}

class _PollDialogState extends State<PollDialog> {
  final _q = TextEditingController();
  final _opsi = [TextEditingController(), TextEditingController()];
  String? _error;

  @override
  void dispose() {
    _q.dispose();
    for (final c in _opsi) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: K.sheetSurface,
    title: const Text('Buat polling'),
    content: SizedBox(
      width: 360,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _q,
              maxLength: 160,
              decoration: const InputDecoration(
                labelText: 'Pertanyaan',
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _opsi.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: _opsi[i],
                  maxLength: 80,
                  decoration: InputDecoration(
                    labelText: 'Pilihan ${i + 1}',
                    counterText: '',
                    suffixIcon: _opsi.length > 2
                        ? IconButton(
                            tooltip: 'Hapus pilihan',
                            onPressed: () => setState(() {
                              _opsi.removeAt(i).dispose();
                            }),
                            icon: const Icon(KyoraIcons.close, size: 16),
                          )
                        : null,
                  ),
                ),
              ),
            if (_opsi.length < 6)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () =>
                      setState(() => _opsi.add(TextEditingController())),
                  icon: const Icon(KyoraIcons.plus, size: 16),
                  label: const Text('Tambah pilihan'),
                ),
              ),
            if (_error != null)
              Text(
                _error!,
                style: const TextStyle(color: K.rose, fontSize: 11.5),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () {
          final q = _q.text.trim();
          final opts = _opsi
              .map((c) => c.text.trim())
              .where((e) => e.isNotEmpty)
              .toList();
          if (q.isEmpty || opts.length < 2) {
            setState(() => _error = 'Isi pertanyaan dan minimal 2 pilihan.');
            return;
          }
          Navigator.pop(context, ChatPoll(q, opts));
        },
        child: const Text('Kirim'),
      ),
    ],
  );
}

/// Siapkan lampiran chat/stiker untuk diunggah (`siapkanMedia` Kotlin):
/// GIF/MP4 apa adanya supaya tetap bergerak (sudah divalidasi
/// [galatLampiranChat]); gambar statis yang melebihi batas jenisnya
/// diperkecil + dikompres JPEG sampai muat.
Future<(Uint8List, String)> siapkanLampiran(
  Uint8List bytes,
  String jenis,
  String nama,
) async {
  final mime = mimeUnggah(bytes, nama);
  if (bytes.length <= batasMedia(jenis) ||
      mime == 'image/gif' ||
      mime == 'video/mp4') {
    return (bytes, mime);
  }
  final hasil = await compute(_kompresStatis, (bytes, batasMedia(jenis)));
  if (hasil == null) {
    throw const AppFailure(
      'Berkas bukan gambar JPEG/PNG/WebP/GIF atau video MP4 yang sah',
    );
  }
  return (hasil, 'image/jpeg');
}

Uint8List? _kompresStatis((Uint8List, int) masukan) {
  final (bytes, batas) = masukan;
  var gambar = img.decodeImage(bytes);
  if (gambar == null) return null;
  // Sisi terpanjang 1600, lalu mutu JPEG turun bertahap sampai muat.
  if (gambar.width > 1600 || gambar.height > 1600) {
    gambar = gambar.width >= gambar.height
        ? img.copyResize(gambar, width: 1600)
        : img.copyResize(gambar, height: 1600);
  }
  for (final mutu in const [88, 76, 64, 52, 40]) {
    final jadi = img.encodeJpg(gambar, quality: mutu);
    if (jadi.length <= batas) return jadi;
  }
  final kecil = img.copyResize(
    gambar,
    width: (gambar.width * 0.6).round().clamp(1, 1600),
  );
  return img.encodeJpg(kecil, quality: 40);
}

/// Helper unggah foto chat; mengembalikan URL media atau melempar error.
Future<String> uploadChatPhoto({
  required BuildContext context,
  required XFile file,
  required String jenis,
}) async {
  final cloud = context.read<AppState>().cloud;
  final bytes = await file.readAsBytes();
  final galat = galatLampiranChat(bytes: bytes, jenis: jenis, nama: file.name);
  if (galat != null) throw AppFailure(galat);
  final (siap, mime) = await siapkanLampiran(bytes, jenis, file.name);
  return cloud.uploadMedia(siap, mime, jenis);
}

/// MIME helper untuk nama berkas.
String mimeForName(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.gif')) return 'image/gif';
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  if (n.endsWith('.mp4')) return 'video/mp4';
  return 'image/jpeg';
}

/// Pastikan URL media memakai server aktif bila relatif.
String resolveMediaUrl(String url) {
  if (!url.startsWith('/')) return url;
  if (!AppConfig.backendConfigured) return url;
  final u = Uri.parse(AppConfig.backendUrl);
  return '${u.scheme}://${u.authority}$url';
}
