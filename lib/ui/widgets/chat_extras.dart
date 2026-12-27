import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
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
  });
  final ValueChanged<String> onSend;
  final String jenisUpload;
  final bool tanpaGif;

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
    final simpananLama = widget.tanpaGif
        ? const <String>[]
        : context.watch<AppState>().savedGifs;
    final koleksi = <String>{..._stiker, ...simpananLama}.toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
          child: Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: K.secondary,
                child: Icon(KyoraIcons.sticker, color: K.accent, size: 18),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Stiker & GIF',
                      style: TextStyle(
                        color: K.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Hanya kamu yang lihat koleksi ini',
                      style: TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ],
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
        maxCrossAxisExtent: 88,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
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
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_uploading)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    const Icon(KyoraIcons.plus, color: Colors.white, size: 26),
                  const SizedBox(height: 4),
                  const Text(
                    'Tambah',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${_stiker.length}/$_maks',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10.5,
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
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: ColoredBox(
              color: K.surface,
              child: Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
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
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: K.gold,
      borderRadius: BorderRadius.circular(50),
    ),
    child: const Text(
      'GIF',
      style: TextStyle(
        color: Color(0xFF241A00),
        fontSize: 9.5,
        fontWeight: FontWeight.w900,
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
  await showDialog<void>(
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
    try {
      final (list, _) = await widget.cloud.stikerDaftar();
      final kunci = _kunciStiker(widget.url);
      if (mounted && list.any((u) => _kunciStiker(u) == kunci)) {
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
    backgroundColor: K.sheetSurface,
    surfaceTintColor: Colors.transparent,
    insetPadding: const EdgeInsets.all(28),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
    child: SizedBox(
      width: 264,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: 'Tutup',
                onPressed: () => Navigator.pop(context),
                style: IconButton.styleFrom(backgroundColor: K.secondary),
                icon: const Icon(KyoraIcons.close, size: 18, color: K.text),
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.network(
                resolveMediaUrl(widget.url),
                width: 176,
                height: 176,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => ColoredBox(
                  color: K.surface,
                  child: const SizedBox(width: 176, height: 176),
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  textStyle: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: _menyimpan || _tersimpan ? null : _simpan,
                icon: Icon(
                  _tersimpan
                      ? Icons.check_circle_rounded
                      : KyoraIcons.bookmarkBorder,
                  size: 17,
                ),
                label: Text(_tersimpan ? 'Tersimpan' : 'Simpan'),
              ),
            ),
          ],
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: K.elevated,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: K.hairlineSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            poll.question,
            style: const TextStyle(
              color: K.text,
              fontSize: 15.5,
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
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: mine == i
                      ? K.action.withValues(alpha: .30)
                      : Colors.white.withValues(alpha: .06),
                  borderRadius: BorderRadius.circular(50),
                  border: Border.all(
                    color: mine == i ? K.accent : K.hairlineSoft,
                  ),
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
                              fontSize: 14,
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
                              color: K.gold,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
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
                          minHeight: 6,
                          backgroundColor: Colors.white12,
                          color: mine == i ? K.gold : K.accent,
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
            style: const TextStyle(color: K.muted, fontSize: 11.5),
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
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
    title: const Text(
      'Buat polling',
      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
    ),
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
