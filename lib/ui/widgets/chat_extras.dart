import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/chat_gif.dart';
import '../../data/media_upload.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'common.dart';

/// Panel stiker & GIF untuk chat: koleksi stiker akun (server `/stiker`),
/// pencarian GIF Giphy, GIF tersimpan, dan unggah stiker baru.
class StickerGifSheet extends StatefulWidget {
  const StickerGifSheet({
    super.key,
    required this.onSend,
    required this.jenisUpload,
    this.tanpaGif = false,
  });
  final ValueChanged<String> onSend;
  final String jenisUpload;
  final bool tanpaGif;

  @override
  State<StickerGifSheet> createState() => _StickerGifSheetState();
}

class _StickerGifSheetState extends State<StickerGifSheet> {
  final _cari = TextEditingController();
  int _tab = 0;
  List<String> _stiker = [];
  int _maks = 30;
  bool _loading = true, _uploading = false;
  String? _error;
  List<GifItem> _gif = [];
  bool _gifLoading = false;
  String? _gifError;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loadStiker();
    if (!widget.tanpaGif) _loadGif('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _cari.dispose();
    super.dispose();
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

  Future<void> _loadGif(String q) async {
    setState(() {
      _gifLoading = true;
      _gifError = null;
    });
    try {
      final list = q.trim().isEmpty
          ? await GifService.trending()
          : await GifService.search(q);
      if (!mounted) return;
      setState(() {
        _gif = list;
        _gifLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _gif = [];
        _gifLoading = false;
        _gifError =
            'GIF online belum bisa dimuat. Kamu masih bisa memakai GIF tersimpan atau menempel tautan GIF.';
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
      judul: 'Hapus stiker ini?',
      labelKonfirmasi: 'Hapus',
      bahaya: true,
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<AppState>().cloud.stikerHapus(url);
      await _loadStiker();
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  void _kirim(String url) {
    Navigator.pop(context);
    widget.onSend(url);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final saved = app.savedGifs;
    // Di dalam showKyoraSheet (handle + padding); sisakan ruangnya.
    final tinggi = MediaQuery.sizeOf(context).height * .56;
    return SafeArea(
      child: SizedBox(
        height: tinggi,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: K.kacaTipis,
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Row(
                        children: [
                          for (var i = 0; i < (widget.tanpaGif ? 1 : 2); i++)
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => setState(() => _tab = i),
                                child: Container(
                                  height: 34,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: _tab == i ? K.kacaKuat : null,
                                    borderRadius: BorderRadius.circular(50),
                                  ),
                                  child: Text(
                                    i == 0 ? 'Stiker' : 'GIF',
                                    style: TextStyle(
                                      color: _tab == i ? K.text : K.muted,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(KyoraIcons.close, size: 20, color: K.accent),
                  ),
                ],
              ),
            ),
            Expanded(child: _tab == 0 ? _gridStiker() : _gridGif(app, saved)),
          ],
        ),
      ),
    );
  }

  Widget _gridStiker() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _stiker.isEmpty) {
      return StatusPanel(title: _error!, onRetry: _loadStiker);
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 84,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: _stiker.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _tambahStiker,
            child: Container(
              decoration: BoxDecoration(
                color: K.accent.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(16),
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
                    Icon(KyoraIcons.plus, color: K.accent, size: 22),
                  const SizedBox(height: 4),
                  const Text(
                    'Buat',
                    style: TextStyle(
                      color: K.text,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${_stiker.length}/$_maks',
                    style: const TextStyle(color: K.muted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
          );
        }
        final url = _stiker[i - 1];
        return GestureDetector(
          onTap: () => _kirim(url),
          onLongPress: () => _hapusStiker(url),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: ColoredBox(
              color: K.surface,
              child: Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    Icon(KyoraIcons.brokenImage, color: K.accent),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _gridGif(AppState app, List<String> saved) {
    final savedItems = saved
        .map((u) => GifItem(u, u, u, 'GIF tersimpan'))
        .toList();
    final items = _cari.text.trim().isEmpty ? [...savedItems, ..._gif] : _gif;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _cari,
                  onChanged: (v) {
                    _debounce?.cancel();
                    _debounce = Timer(
                      const Duration(milliseconds: 450),
                      () => _loadGif(v),
                    );
                  },
                  decoration: InputDecoration(
                    hintText: 'Cari GIF…',
                    prefixIcon: Icon(
                      KyoraIcons.search,
                      size: 18,
                      color: K.accent,
                    ),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Tambah tautan GIF',
                onPressed: () => _tambahUrlGif(app),
                icon: Icon(KyoraIcons.plus, color: K.accent),
              ),
            ],
          ),
        ),
        if (saved.isNotEmpty && _cari.text.trim().isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 0, 18, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'GIF tersimpan',
                style: TextStyle(color: K.muted, fontSize: 11),
              ),
            ),
          ),
        Expanded(
          child: _gifLoading && _gif.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
              ? StatusPanel(
                  title: _gifError ?? 'GIF tidak ditemukan',
                  subtitle:
                      'Coba kata lain, atau tambahkan tautan GIF langsung dengan tombol +.',
                  icon: KyoraIcons.image,
                  onRetry: _gifError != null
                      ? () => _loadGif(_cari.text)
                      : null,
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 128,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.1,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final g = items[i];
                    final isSaved = saved.contains(g.url);
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: GestureDetector(
                            onTap: () => _kirim(g.url),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: ColoredBox(
                                color: K.surface,
                                child: Image.network(
                                  g.preview,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Icon(
                                    KyoraIcons.brokenImage,
                                    color: K.accent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 2,
                          top: 2,
                          child: IconButton(
                            tooltip: isSaved
                                ? 'Hapus dari GIF tersimpan'
                                : 'Simpan GIF',
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              if (isSaved) {
                                await app.removeGif(g.url);
                              } else {
                                await app.saveGif(g.url);
                              }
                            },
                            icon: Icon(
                              isSaved
                                  ? KyoraIcons.bookmark
                                  : KyoraIcons.bookmarkBorder,
                              size: 17,
                              color: isSaved ? K.gold : Colors.white,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _tambahUrlGif(AppState app) async {
    final ctrl = TextEditingController();
    final url = await showKyoraDialog<String>(
      context,
      judul: 'Tambah tautan GIF',
      anak: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'https://…'),
      ),
      labelKonfirmasi: 'Simpan',
      onKonfirmasi: () => Navigator.pop(context, ctrl.text.trim()),
    );
    ctrl.dispose();
    if (url == null || !url.startsWith('http') || !mounted) return;
    await app.saveGif(url);
    if (mounted) setState(() {});
  }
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
                  color: mine == i ? K.pilihanBrush : K.kacaTipis,
                  borderRadius: BorderRadius.circular(14),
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
                          backgroundColor: K.kacaKuat,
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
            style: const TextStyle(color: K.muted, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

/// Baris reaksi pengumuman/chat global (6 reaksi vektor — tanpa emoji OS, DESIGN.md §6).
class ReactionBar extends StatelessWidget {
  const ReactionBar({super.key, required this.hasil, required this.onReact});
  final HasilPoll? hasil;
  final ValueChanged<int> onReact;
  static const _icons = <(IconData, Color)>[
    (Icons.thumb_up_rounded, Color(0xFF60A5FA)),
    (KyoraIcons.favorite, Color(0xFFF43F5E)),
    (KyoraIcons.whatshot, Color(0xFFFB923C)),
    (Icons.sentiment_very_satisfied_rounded, Color(0xFFFACC15)),
    (Icons.bolt_rounded, Color(0xFFA78BFA)),
    (Icons.sentiment_dissatisfied_rounded, Color(0xFF94A3B8)),
  ];

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (var i = 0; i < _icons.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onReact(i),
              child: Container(
                constraints: const BoxConstraints(minWidth: 36, minHeight: 32),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: hasil?.mine == i ? K.pilihanBrush : K.kacaSedang,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_icons[i].$1, size: 16, color: _icons[i].$2),
                    if ((hasil?.counts.length ?? 0) > i &&
                        hasil!.counts[i] > 0) ...[
                      const SizedBox(width: 4),
                      Text(
                        '${hasil!.counts[i]}',
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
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
  // Popup keputusan lewat komponen bersama: solid #141319, radius 28,
  // tombol pil Batal/Kirim. Batal mengembalikan `false` (konvensi
  // KyoraAlertDialog); pemanggil memeriksa tipe hasil.
  Widget build(BuildContext context) => KyoraAlertDialog(
    judul: 'Buat polling',
    labelKonfirmasi: 'Kirim',
    onKonfirmasi: () {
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
    anak: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 360),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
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
                            icon: Icon(
                              KyoraIcons.close,
                              size: 16,
                              color: K.accent,
                            ),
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
                  icon: Icon(KyoraIcons.plus, size: 16, color: K.accent),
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
