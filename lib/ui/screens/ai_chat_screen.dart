import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/ai_kyora.dart';
import '../../data/sesi_ai.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/kyoai_fx.dart';
import '../widgets/markdown_ai.dart';
import 'ai_jadwal_screen.dart';
import 'detail_screen.dart';

/// Kyoai, asisten Kyora: tanya-jawab dengan AI di server (Gemini).
/// Riwayat tersimpan di server per pengguna selama 3 hari, jadi
/// keluar/back tidak hilang. Tampilan Developer sama seperti user;
/// hanya perintah kelola lewat chat dan nama model di subjudul
/// yang khusus Developer. Gelembung solid, tanpa border, di atas
/// backdrop gradasi yang sama dengan halaman lain.
class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key});
  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

Color get _permukaanAi => permukaanKyoai;
Color get _permukaanKartuAi =>
    Color.alphaBlend(Colors.white.withValues(alpha: .035), K.latarTengah);

class _AiChatScreenState extends State<AiChatScreen> {
  static const _saran = [
    'Cari anime action yang seru',
    'Anime apa yang tayang hari ini?',
    'Rekomendasi anime buat ditonton malam ini',
  ];
  // Batasnya 500 kata per pesan; karakter dilonggarkan supaya
  // 500 kata yang sah tidak terpotong duluan.
  static const _maksInput = 10000;

  final TextEditingController _input = TextEditingController();
  final ScrollController _gulir = ScrollController();
  late final SesiAi _sesi;
  List<PesanAi> get _pesan => _sesi.pesan;
  StatusAi? _status;
  bool _memuatStatus = true;
  bool _mengirim = false;
  String? _galatStatus;
  String? _galatKirim;
  List<LangkahAi> _proses = const [];
  int _prosesSelesai = 0;
  Timer? _timerProses;
  PesanAi? _baru;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _sesi = SesiAi.untuk(app.preferences, app.user?.id ?? '');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_sesi.tunggu != null) {
        _mintaBalasan();
      } else if (_pesan.isNotEmpty && _pesan.last.dariUser) {
        setState(() => _galatKirim = 'Balasan belum diterima.');
      }
      _muatStatus();
      _keBawah();
    });
  }

  @override
  void dispose() {
    _timerProses?.cancel();
    _input.dispose();
    _gulir.dispose();
    super.dispose();
  }

  Future<void> _muatStatus({bool senyap = false}) async {
    if (!senyap) {
      setState(() {
        _memuatStatus = true;
        _galatStatus = null;
      });
    }
    try {
      final cloud = context.read<AppState>().cloud;
      final status = await cloud.aiStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
        _memuatStatus = false;
        _galatStatus = null;
      });
      if (_sesi.tunggu == null) {
        final riwayat = await cloud.aiRiwayat().catchError(
          (_) => const <PesanAi>[],
        );
        // Salinan lokal hanya diganti bila server sama lengkapnya.
        if (!mounted ||
            _sesi.tunggu != null ||
            riwayat.isEmpty ||
            riwayat.length < _pesan.length) {
          return;
        }
        setState(() {
          _pesan
            ..clear()
            ..addAll(riwayat);
          _galatKirim = null;
        });
        _sesi.simpan();
        _keBawah();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _memuatStatus = false;
        // Status lama tetap dipakai bila penyegaran senyap gagal.
        if (_status == null) _galatStatus = friendlyError(e);
      });
    }
  }

  void _keBawah() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_gulir.hasClients) return;
      _gulir.animateTo(
        _gulir.position.maxScrollExtent,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutQuart,
      );
    });
  }

  /// Pesan yang sedang dibalas (geser gelembung atau tombol Balas).
  PesanAi? _balas;

  void _mulaiBalas(PesanAi pesan) {
    HapticFeedback.selectionClick();
    setState(() => _balas = pesan);
  }

  Future<void> _salin(PesanAi pesan) async {
    await Clipboard.setData(ClipboardData(text: pesan.content));
    if (mounted) message(context, 'Pesan disalin.');
  }

  Future<void> _kirim([String? teksSaran]) async {
    var teks = (teksSaran ?? _input.text).trim();
    final status = _status;
    if (teks.isEmpty || _mengirim || status == null) return;
    final dibalas = _balas;
    if (dibalas != null) teks = denganKutipan(dibalas, teks);
    if (hitungKataAi(teks) > maksKataAi) {
      setState(
        () => _galatKirim =
            'Waduh, pesanmu kepanjangan. Batasnya 500 kata per '
            'pesan ya. Ringkas sedikit lalu kirim lagi, nanti kubantu!',
      );
      return;
    }
    // Developer tetap bisa mengirim walau AI mati/belum siap: perintah
    // kelola lewat chat dijalankan server tanpa model.
    if (!status.bisaChat && !status.developer) {
      setState(() => _galatKirim = status.alasanBelumBisa);
      return;
    }
    setState(() {
      _pesan.add(PesanAi.user(teks));
      _sesi.simpan();
      _input.clear();
      _balas = null;
      _proses = langkahTebakanAi(teks, developer: status.developer);
      _prosesSelesai = 0;
    });
    await _mintaBalasan();
  }

  /// Minta balasan untuk riwayat saat ini (pesan terakhir dari user).
  /// Dipakai kirim baru dan tombol coba lagi sesudah gagal.
  Future<void> _mintaBalasan() async {
    if (_mengirim || _pesan.isEmpty || !_pesan.last.dariUser) return;
    setState(() {
      _mengirim = true;
      _galatKirim = null;
    });
    if (_proses.isEmpty) {
      _proses = langkahTebakanAi(
        _pesan.last.content,
        developer: _status?.developer ?? false,
      );
      _prosesSelesai = 0;
    }
    _mulaiAnimasiProses();
    _keBawah();
    try {
      final cloud = context.read<AppState>().cloud;
      final hasil = await _sesi.minta(() => cloud.aiChat(List.of(_pesan)));
      if (!mounted) return;
      _timerProses?.cancel();
      setState(() {
        _proses = const [];
        _prosesSelesai = 0;
        if (hasil.balasan.isEmpty) {
          _galatKirim = 'Kyoai belum memberi balasan. Coba lagi.';
        } else {
          _status = _status?.copyWith(kuota: hasil.kuota);
          _baru = _pesan.last;
        }
      });
    } catch (e) {
      _timerProses?.cancel();
      if (mounted) setState(() => _proses = const []);
      if (!mounted) return;
      // Pesan ramah dari server: AI mati/key belum diisi (503) atau
      // kuota habis/terlalu cepat (429).
      setState(() => _galatKirim = friendlyError(e));
      unawaited(_muatStatus(senyap: true));
    } finally {
      if (mounted) {
        setState(() => _mengirim = false);
        _keBawah();
      }
    }
  }

  void _mulaiAnimasiProses() {
    _timerProses?.cancel();
    if (_proses.length < 2) return;
    _timerProses = Timer.periodic(const Duration(milliseconds: 900), (_) {
      if (!mounted) return;
      // Langkah terakhir tetap "berjalan" sampai jawaban tiba.
      if (_prosesSelesai < _proses.length - 1) {
        setState(() => _prosesSelesai++);
      }
    });
  }

  Future<void> _hapusRiwayat() async {
    final yakin = await showDialogHalus<bool>(
      context: context,
      builder: (_) => const KyoraAlertDialog(
        judul: 'Hapus riwayat chat?',
        isi:
            'Semua riwayat chat dengan Kyoai kamu dihapus dari server '
            'tidak bisa dikembalikan. Chat baru mulai bersih.',
        labelKonfirmasi: 'Ya, hapus',
        bahaya: true,
      ),
    );
    if (yakin != true || !mounted) return;
    try {
      await context.read<AppState>().cloud.aiHapusRiwayat();
      if (!mounted) return;
      setState(() {
        _pesan.clear();
        _sesi.simpan();
        _galatKirim = null;
      });
      message(context, 'Riwayat chat dengan Kyoai terhapus.');
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  String get _subjudul {
    final status = _status;
    if (status == null) return 'Asisten Kyora';
    if (status.developer) {
      final kuota = status.kuota.tanpaBatas
          ? 'Tanpa batas (Developer)'
          : 'Kuota ${status.kuota.label.toLowerCase()}';
      return status.model.isEmpty ? kuota : '${status.model} · $kuota';
    }
    // User biasa & admin: tanpa nama model/detail teknis.
    if (_mengirim) return 'Sedang bekerja…';
    if (!status.aktif) return 'Sedang dimatikan';
    if (!status.siap) return 'Belum disiapkan';
    return 'Siap · sisa kuota ${status.kuota.sisa ?? 0}';
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final status = _status;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LatarKyoai(
        child: SafeArea(
          child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad - 8, 4, pad - 8, 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(KyoraIcons.arrowBack, color: K.accent),
                  ),
                  BolaKyoai(ukuran: 36, sibuk: _mengirim),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          status?.nama ?? 'Kyoai',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _subjudul,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: K.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  if (status?.developer ?? false)
                    IconButton(
                      tooltip: 'Jadwal',
                      onPressed: () => openPage(context, const AiJadwalScreen()),
                      icon: const Icon(Icons.event_repeat, color: K.muted),
                    ),
                  if (_pesan.isNotEmpty && !_mengirim)
                    IconButton(
                      tooltip: 'Hapus riwayat',
                      onPressed: _hapusRiwayat,
                      icon: const Icon(
                        KyoraIcons.deleteSweep,
                        color: K.muted,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(child: _isi(pad)),
            if (status != null) _kolomKirim(pad, status),
          ],
          ),
        ),
      ),
    );
  }

  Widget _isi(double pad) {
    final status = _status;
    if (status == null && _pesan.isEmpty) {
      if (_memuatStatus) {
        return const Center(
          child: CircularProgressIndicator(strokeWidth: 2.5),
        );
      }
      return StatusPanel(
        title: 'Kyoai belum bisa dimuat',
        subtitle: _galatStatus,
        onRetry: _muatStatus,
      );
    }
    if (_pesan.isEmpty && !_mengirim) return _keadaanAwal(pad, status!);
    return ListView.builder(
      controller: _gulir,
      padding: EdgeInsets.fromLTRB(pad, 12, pad, 8),
      itemCount: _pesan.length + (_proses.isNotEmpty ? 1 : 0) + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'Riwayat tersimpan 3 hari, lalu terhapus otomatis.',
              textAlign: TextAlign.center,
              style: TextStyle(color: K.muted, fontSize: 11.5),
            ),
          );
        }
        final j = i - 1;
        if (j >= _pesan.length) {
          return _ProsesAi(_proses, selesai: _prosesSelesai);
        }
        final pesan = _pesan[j];
        return TweenAnimationBuilder<double>(
          key: ObjectKey(pesan),
          tween: Tween(begin: identical(pesan, _baru) ? 0 : 1, end: 1),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          onEnd: () => _baru = null,
          builder: (_, t, child) => Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset((pesan.dariUser ? 24 : -24) * (1 - t), (1 - t) * 10),
              child: Transform.scale(
                scale: .96 + .04 * t,
                alignment: pesan.dariUser
                    ? Alignment.bottomRight
                    : Alignment.bottomLeft,
                child: child,
              ),
            ),
          ),
          child: _Gelembung(
            pesan,
            onBalas: () => _mulaiBalas(pesan),
            onSalin: () => unawaited(_salin(pesan)),
          ),
        );
      },
    );
  }

  Widget _keadaanAwal(double pad, StatusAi status) => ListView(
    padding: EdgeInsets.fromLTRB(pad, 48, pad, 24),
    children: [
      MasukHalus(
        child: Column(
          children: [
            const BolaKyoai(ukuran: 76),
            const SizedBox(height: 18),
            Text(
              'Halo, aku ${status.nama}!',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: K.text,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              status.bisaChat
                  ? (status.developer
                        ? 'Halo, Developer. Bilang saja maumu, biar aku '
                              'yang cek dan urus.'
                        : 'Tanya soal anime, jadwal tayang, atau rekomendasi '
                              'tontonan. Riwayat tersimpan 3 hari. '
                              'Jawaban AI bisa saja keliru.')
                  : status.alasanBelumBisa,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: K.muted,
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
      if (status.bisaChat) ...[
        const SizedBox(height: 26),
        for (var i = 0; i < _saran.length; i++)
          MasukHalus(
            urutan: i + 1,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: _permukaanKartuAi,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _kirim(_saran[i]),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _saran[i],
                            style: const TextStyle(
                              color: K.secondaryText,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          KyoraIcons.send,
                          color: K.accent,
                          size: 16,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ],
  );

  Widget _kolomKirim(double pad, StatusAi status) {
    final bisa = status.bisaChat || status.developer;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 4, pad, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_galatKirim != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  K.rose.withValues(alpha: .14),
                  K.latarTengah,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Icon(KyoraIcons.info, color: K.rose, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _galatKirim!,
                      style: const TextStyle(
                        color: K.secondaryText,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                  if (!_mengirim &&
                      _pesan.isNotEmpty &&
                      _pesan.last.dariUser &&
                      bisa)
                    TextButton(
                      onPressed: _mintaBalasan,
                      child: const Text('Coba lagi'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ] else if (!bisa && _pesan.isNotEmpty) ...[
            Text(
              status.alasanBelumBisa,
              textAlign: TextAlign.center,
              style: const TextStyle(color: K.muted, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
          ],
          if (_balas != null) ...[
            Row(
              children: [
                Expanded(
                  child: _Kutipan(
                    '${_balas!.dariUser ? 'Kamu' : 'Kyoai'}: '
                    '${cuplikanAi(_balas!.content)}',
                  ),
                ),
                IconButton(
                  tooltip: 'Batal balas',
                  onPressed: () => setState(() => _balas = null),
                  icon: const Icon(Icons.close, color: K.muted, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  enabled: bisa,
                  maxLength: _maksInput,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _kirim(),
                  style: const TextStyle(color: K.text, fontSize: 14.5),
                  decoration: InputDecoration(
                    hintText: bisa
                        ? 'Tanya apa saja…'
                        : 'Kyoai belum tersedia',
                    counterText: '',
                    filled: true,
                    fillColor: _permukaanAi,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 13,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(26),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(26),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(26),
                      borderSide: const BorderSide(color: kyoaiUngu, width: 1.4),
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(26),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutQuart,
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: bisa && !_mengirim ? null : K.secondary,
                  gradient: bisa && !_mengirim ? kyoaiGradasi : null,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  tooltip: 'Kirim',
                  onPressed: bisa && !_mengirim ? () => _kirim() : null,
                  icon: Icon(
                    KyoraIcons.send,
                    color: bisa && !_mengirim ? Colors.white : K.muted,
                    size: 20,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Gelembung extends StatelessWidget {
  const _Gelembung(this.pesan, {required this.onBalas, required this.onSalin});
  final PesanAi pesan;
  final VoidCallback onBalas, onSalin;

  @override
  Widget build(BuildContext context) {
    final sendiri = pesan.dariUser;
    final (kutipan, teks) = pisahKutipan(pesan.content);
    final gelembung = Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Align(
        alignment: sendiri ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .85,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    // Solid, tidak transparan: terbaca di atas latar.
                    color: sendiri ? null : _permukaanAi,
                    gradient: sendiri
                        ? const LinearGradient(
                            colors: [Color(0xFF6D4AE0), Color(0xFF2F6FD6)],
                          )
                        : null,
                    border: sendiri
                        ? null
                        : Border.all(color: kyoaiUngu.withValues(alpha: .28)),
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(20),
                      topRight: const Radius.circular(20),
                      bottomLeft: Radius.circular(sendiri ? 20 : 6),
                      bottomRight: Radius.circular(sendiri ? 6 : 20),
                    ),
                  ),
                  child: sendiri
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (kutipan.isNotEmpty) ...[
                              _Kutipan(kutipan),
                              const SizedBox(height: 6),
                            ],
                            Text(
                              teks,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                height: 1.45,
                              ),
                            ),
                          ],
                        )
                      : MarkdownAi(teks),
              ),
              if (!sendiri)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (label, aksi) in [
                      ('Balas', onBalas),
                      ('Salin', onSalin),
                    ])
                      TextButton(
                        onPressed: aksi,
                        style: TextButton.styleFrom(
                          foregroundColor: K.muted,
                          minimumSize: const Size(48, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          textStyle: const TextStyle(fontSize: 11.5),
                        ),
                        child: Text(label),
                      ),
                  ],
                ),
              if (pesan.hasil.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (final h in pesan.hasil.take(6))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _KartuHasilAi(h),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
    // Geser ke kanan = balas; gelembung kembali ke tempatnya.
    return Dismissible(
      key: ObjectKey(pesan),
      direction: DismissDirection.startToEnd,
      dismissThresholds: const {DismissDirection.startToEnd: .25},
      confirmDismiss: (_) async {
        onBalas();
        return false;
      },
      child: GestureDetector(onLongPress: onBalas, child: gelembung),
    );
  }
}

/// Potongan pesan yang dibalas.
class _Kutipan extends StatelessWidget {
  const _Kutipan(this.teks);
  final String teks;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .28),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      teks,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: K.secondaryText, fontSize: 12),
    ),
  );
}

/// Kartu hasil katalog di bawah balasan AI: ketuk membuka detail judul.
class _KartuHasilAi extends StatelessWidget {
  const _KartuHasilAi(this.hasil);
  final HasilKatalogAi hasil;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _permukaanKartuAi,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => openPage(context, DetailScreen(slug: hasil.slugPenuh)),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 40,
                  height: 56,
                  child: hasil.poster.isEmpty
                      ? Container(
                          color: _permukaanAi,
                          child: Icon(
                            KyoraIcons.playArrow,
                            color: K.accent,
                            size: 18,
                          ),
                        )
                      : Image.network(
                          hasil.poster,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            color: _permukaanAi,
                            child: Icon(
                              KyoraIcons.playArrow,
                              color: K.accent,
                              size: 18,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasil.judul,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasil.ringkas,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: K.muted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Icon(KyoraIcons.chevronRight, color: K.muted, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

/// Indikator proses: tiga titik bergelombang dan satu label langkah.
class _ProsesAi extends StatefulWidget {
  const _ProsesAi(this.langkah, {required this.selesai});
  final List<LangkahAi> langkah;
  final int selesai;

  @override
  State<_ProsesAi> createState() => _ProsesAiState();
}

class _ProsesAiState extends State<_ProsesAi>
    with SingleTickerProviderStateMixin {
  late final AnimationController _denyut = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _denyut.stop();
    } else if (!_denyut.isAnimating) {
      _denyut.repeat();
    }
  }

  @override
  void dispose() {
    _denyut.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i = math.min(widget.selesai, widget.langkah.length - 1);
    final label = widget.langkah[i].label;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: _permukaanAi,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _denyut,
                builder: (_, _) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var t = 0; t < 3; t++)
                      Transform.translate(
                        offset: Offset(
                          0,
                          -3 *
                              math.max(
                                0,
                                math.sin(
                                  (_denyut.value - t * .15) * 2 * math.pi,
                                ),
                              ),
                        ),
                        child: Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.only(right: 4),
                          decoration: const BoxDecoration(
                            gradient: kyoaiGradasi,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    label,
                    key: ValueKey(label),
                    style: const TextStyle(color: K.muted, fontSize: 13),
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
