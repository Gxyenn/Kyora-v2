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
///
/// Bukan bottom sheet: panel ini duduk di bawah bar input menggantikan
/// area keyboard (`PanelBawahChat`), dengan tab Stiker | GIF. Mengirim
/// tidak menutup panel (Kotlin `StikerPanel` tetap terbuka).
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

  /// Kategori aktif (`null` = trending) dan kata pencarian terakhir,
  /// untuk paginasi "Muat lagi".
  String? _kategori;
  String _kueriGif = '';
  bool _gifHabis = false;
  bool _gifMuatLagi = false;

  /// Penjaga balapan: respons pencarian lama tidak menimpa yang baru.
  int _generasiGif = 0;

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

  Future<void> _loadGif(String q, {bool tambah = false}) async {
    final generasi = tambah ? _generasiGif : ++_generasiGif;
    if (!tambah) _kueriGif = q.trim();
    setState(() {
      if (tambah) {
        _gifMuatLagi = true;
      } else {
        _gifLoading = true;
        _gifHabis = false;
      }
      _gifError = null;
    });
    try {
      final offset = tambah ? _gif.length : 0;
      final list = _kueriGif.isEmpty
          ? await GifService.trending(offset: offset)
          : await GifService.search(_kueriGif, offset: offset);
      if (!mounted || generasi != _generasiGif) return;
      setState(() {
        if (tambah) {
          final ada = _gif.map((g) => g.url).toSet();
          _gif = [..._gif, ...list.where((g) => !ada.contains(g.url))];
        } else {
          _gif = list;
        }
        _gifHabis = list.length < GifService.ukuranHalaman;
        _gifLoading = false;
        _gifMuatLagi = false;
      });
    } catch (_) {
      if (!mounted || generasi != _generasiGif) return;
      setState(() {
        if (!tambah) _gif = [];
        _gifLoading = false;
        _gifMuatLagi = false;
        _gifError =
            'GIF online belum bisa dimuat. Kamu masih bisa memakai GIF tersimpan atau menempel tautan GIF.';
      });
    }
  }

  void _pilihKategori(String? kueri) {
    _debounce?.cancel();
    _cari.clear();
    setState(() => _kategori = kueri);
    _loadGif(kueri ?? '');
  }

  /// Pratinjau GIF sebelum dikirim: animasi penuh, judul, simpan, kirim.
  /// Ketuk grid tidak langsung mengirim supaya tidak salah kirim.
  Future<void> _pratinjauGif(AppState app, GifItem g) async {
    if (g.melebihiBatasDurasi) {
      message(
        context,
        AppFailure(
          'Durasi GIF ${g.durasi!.inSeconds} detik melebihi batas '
          '${maksDurasiGif.inSeconds} detik.',
        ),
      );
      return;
    }
    final kirim = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: K.sheetSurface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: ColoredBox(
                  color: K.surface,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: Image.network(
                      g.url,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const SizedBox(
                        height: 180,
                        child: Icon(KyoraIcons.brokenImage, color: K.muted),
                      ),
                    ),
                  ),
                ),
              ),
              if (g.title.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  g.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: K.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        if (app.savedGifs.contains(g.url)) {
                          await app.removeGif(g.url);
                        } else {
                          await app.saveGif(g.url);
                        }
                        if (sheet.mounted) Navigator.pop(sheet, false);
                      },
                      icon: Icon(
                        app.savedGifs.contains(g.url)
                            ? KyoraIcons.bookmark
                            : KyoraIcons.bookmarkBorder,
                        size: 17,
                      ),
                      label: Text(
                        app.savedGifs.contains(g.url)
                            ? 'Hapus simpanan'
                            : 'Simpan GIF',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.pop(sheet, true),
                      icon: const Icon(KyoraIcons.send, size: 17),
                      label: const Text('Kirim GIF'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (kirim == true && mounted) _kirim(g.url);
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

  void _kirim(String url) => widget.onSend(url);

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final saved = app.savedGifs;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: K.surface,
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
                          // Polos aksen, tanpa gradien.
                          color: _tab == i ? K.action : null,
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          i == 0 ? 'Stiker' : 'GIF',
                          style: TextStyle(
                            color: _tab == i ? Colors.white : K.muted,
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
        Expanded(child: _tab == 0 ? _gridStiker() : _gridGif(app, saved)),
      ],
    );
  }

  Widget _gridStiker() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _stiker.isEmpty) {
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
                    const Icon(KyoraIcons.plus, color: K.text, size: 22),
                  const SizedBox(height: 4),
                  const Text(
                    'Buat',
                    style: TextStyle(
                      color: K.text,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${_stiker.length}/$_maks',
                    style: const TextStyle(color: K.muted, fontSize: 9),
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
                    const Icon(KyoraIcons.brokenImage, color: K.muted),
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
    final tampilSimpanan = _cari.text.trim().isEmpty && _kategori == null;
    final items = tampilSimpanan ? [...savedItems, ..._gif] : _gif;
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
                    _kategori = null;
                    _debounce?.cancel();
                    _debounce = Timer(
                      const Duration(milliseconds: 450),
                      () => _loadGif(v),
                    );
                    setState(() {});
                  },
                  decoration: InputDecoration(
                    hintText: 'Cari GIF…',
                    prefixIcon: const Icon(KyoraIcons.search, size: 18),
                    isDense: true,
                    suffixIcon: _cari.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Bersihkan pencarian',
                            icon: const Icon(KyoraIcons.close, size: 16),
                            onPressed: () => _pilihKategori(null),
                          ),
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
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            itemCount: kategoriGif.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (_, i) {
              final (label, kueri) = kategoriGif[i];
              final aktif = _cari.text.trim().isEmpty && _kategori == kueri;
              return ChoiceChip(
                label: Text(label),
                selected: aktif,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => _pilihKategori(kueri),
              );
            },
          ),
        ),
        if (saved.isNotEmpty && _cari.text.trim().isEmpty && _kategori == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'GIF tersimpan (${saved.length}) · ketuk untuk pratinjau',
                style: const TextStyle(color: K.muted, fontSize: 11),
              ),
            ),
          ),
        Expanded(
          child: _gifLoading && _gif.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
              ? SingleChildScrollView(
                  child: StatusPanel(
                    title: _gifError ?? 'GIF tidak ditemukan',
                    subtitle:
                        'Coba kata lain, atau tambahkan tautan GIF langsung dengan tombol +.',
                    icon: KyoraIcons.image,
                    onRetry: _gifError != null
                        ? () => _loadGif(_cari.text)
                        : null,
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 128,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.1,
                  ),
                  itemCount: items.length + (_gifHabis ? 0 : 1),
                  itemBuilder: (context, i) {
                    if (i >= items.length) {
                      return Center(
                        child: _gifMuatLagi
                            ? const CircularProgressIndicator()
                            : TextButton.icon(
                                onPressed: () =>
                                    _loadGif(_kueriGif, tambah: true),
                                icon: const Icon(KyoraIcons.plus, size: 16),
                                label: const Text('Muat lagi'),
                              ),
                      );
                    }
                    final g = items[i];
                    final isSaved = saved.contains(g.url);
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: GestureDetector(
                            onTap: () => _pratinjauGif(app, g),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: ColoredBox(
                                color: K.surface,
                                child: Image.network(
                                  g.preview,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const Icon(
                                    KyoraIcons.brokenImage,
                                    color: K.muted,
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
    if (url == null || url.isEmpty || !mounted) return;
    if (!tautanGifSah(url)) {
      message(
        context,
        const AppFailure(
          'Tautan harus alamat GIF langsung (http/https berakhiran .gif).',
        ),
      );
      return;
    }
    await app.saveGif(url);
    if (mounted) setState(() {});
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

/// Popup kecil saat stiker terkirim diketuk (global/DM/pengumuman/clan):
/// thumbnail + simpan ke koleksi stiker akun lewat `POST /stiker`
/// (idempoten di server, jadi stiker sendiri pun aman disimpan ulang).
/// Bukan preview fullscreen — itu tetap untuk foto.
Future<void> tampilkanPopupStiker(BuildContext context, String url) async {
  if (url.trim().isEmpty) return;
  final cloud = context.read<AppState>().cloud;
  var menyimpan = false;
  final tersimpan = await showDialog<bool>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setState) => AlertDialog(
        backgroundColor: K.sheetSurface,
        contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.network(
                resolveMediaUrl(url),
                width: 160,
                height: 160,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox(
                  width: 160,
                  height: 160,
                  child: Icon(KyoraIcons.brokenImage, color: K.muted),
                ),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: menyimpan
                  ? null
                  : () async {
                      setState(() => menyimpan = true);
                      try {
                        await cloud.stikerTambah(url);
                        if (dialog.mounted) Navigator.pop(dialog, true);
                      } catch (e) {
                        if (dialog.mounted) {
                          setState(() => menyimpan = false);
                          message(dialog, e);
                        }
                      }
                    },
              icon: menyimpan
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(KyoraIcons.sticker, size: 17),
              label: const Text('Simpan ke koleksi stiker'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: menyimpan ? null : () => Navigator.pop(dialog, false),
            child: const Text('Tutup'),
          ),
        ],
      ),
    ),
  );
  if (tersimpan == true && context.mounted) {
    message(context, const AppFailure('Stiker disimpan ke koleksi.'));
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
