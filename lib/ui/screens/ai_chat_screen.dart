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
import '../widgets/markdown_ai.dart';
import 'detail_screen.dart';

/// Chat AI Kyora: tanya-jawab dengan AI di server (Gemini).
/// Riwayat tersimpan di server per pengguna selama 3 hari, jadi
/// keluar/back tidak hilang. Panel kelola hanya untuk developer.
/// Gelembung solid (tidak transparan) supaya terbaca di atas latar.
class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key});
  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

/// Permukaan solid Chat AI (bukan kaca transparan).
const _solidAi = Color(0xFF232130);
const _solidKartuAi = Color(0xFF201E2B);
const _garisAi = Color(0xFF34313F);

class _AiChatScreenState extends State<AiChatScreen> {
  static const _saran = [
    'Cari anime action yang seru',
    'Anime apa yang tayang hari ini?',
    'Rekomendasi anime buat ditonton malam ini',
  ];
  static const _maksInput = 1000;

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

  Future<void> _kirim([String? teksSaran]) async {
    final teks = (teksSaran ?? _input.text).trim();
    final status = _status;
    if (teks.isEmpty || _mengirim || status == null) return;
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
          _galatKirim = 'AI belum memberi balasan. Coba lagi.';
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
            'Semua riwayat Chat AI kamu dihapus dari server dan '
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
      message(context, 'Riwayat Chat AI terhapus.');
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  Future<void> _bukaPanel() async {
    await openPage(context, const _PanelKelolaAi());
    if (mounted) unawaited(_muatStatus(senyap: true));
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
      backgroundColor: K.latarAtas,
      body: SafeArea(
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          status?.nama ?? 'Chat AI',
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
                  if (_pesan.isNotEmpty && !_mengirim)
                    IconButton(
                      tooltip: 'Hapus riwayat',
                      onPressed: _hapusRiwayat,
                      icon: const Icon(
                        KyoraIcons.deleteSweep,
                        color: K.muted,
                      ),
                    ),
                  if (status?.developer ?? false)
                    IconButton(
                      tooltip: 'Kelola AI',
                      onPressed: _bukaPanel,
                      icon: Icon(KyoraIcons.settings, color: K.accent),
                    ),
                ],
              ),
            ),
            Expanded(child: _isi(pad)),
            if (status != null) _kolomKirim(pad, status),
          ],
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
        title: 'Chat AI belum bisa dimuat',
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
              : const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          onEnd: () => _baru = null,
          builder: (_, t, child) => Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, (1 - t) * 10),
              child: child,
            ),
          ),
          child: _Gelembung(pesan),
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
            Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _solidAi,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.auto_awesome_rounded,
                color: K.accent,
                size: 30,
              ),
            ),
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
                        ? 'Halo Developer! Tanya anime/jadwal, atau '
                              'perintah kelola langsung: "status server", '
                              '"cari user …", "backup pintar". Ketik '
                              '"bantuan kelola" buat daftarnya.'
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
                color: _solidKartuAi,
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
                  K.latarAtas,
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
                        : 'Chat AI belum tersedia',
                    counterText: '',
                    filled: true,
                    fillColor: _solidAi,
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
                      borderSide: BorderSide.none,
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
                  color: bisa && !_mengirim ? K.action : K.secondary,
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
  const _Gelembung(this.pesan);
  final PesanAi pesan;

  @override
  Widget build(BuildContext context) {
    final sendiri = pesan.dariUser;
    final teks = pesan.content;
    return Padding(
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
                    color: sendiri
                        ? Color.lerp(K.action, K.latarAtas, .22)
                        : _solidAi,
                    border: sendiri ? null : Border.all(color: _garisAi),
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(20),
                      topRight: const Radius.circular(20),
                      bottomLeft: Radius.circular(sendiri ? 20 : 6),
                      bottomRight: Radius.circular(sendiri ? 6 : 20),
                    ),
                  ),
                  child: sendiri
                      ? SelectableText(
                          teks,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            height: 1.45,
                          ),
                        )
                      : MarkdownAi(teks),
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
  }
}

/// Kartu hasil katalog di bawah balasan AI: ketuk membuka detail judul.
class _KartuHasilAi extends StatelessWidget {
  const _KartuHasilAi(this.hasil);
  final HasilKatalogAi hasil;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _solidKartuAi,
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
                          color: _solidAi,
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
                            color: _solidAi,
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
            color: _solidAi,
            border: Border.all(color: _garisAi),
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
                          decoration: BoxDecoration(
                            color: K.accent,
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

// ------------------------------------------------- panel kelola developer ----

class _AksiTetap {
  const _AksiTetap(
    this.kunci,
    this.label,
    this.keterangan,
    this.ikon, {
    this.bahaya = false,
  });
  final String kunci;
  final String label;
  final String keterangan;
  final IconData ikon;
  final bool bahaya;
}

const _aksiTetap = [
  _AksiTetap(
    'status',
    'Status server',
    'Lihat keadaan server sekarang',
    Icons.dns_rounded,
  ),
  _AksiTetap(
    'restart-backend',
    'Restart backend',
    'Muat ulang layanan Kyora',
    Icons.restart_alt_rounded,
    bahaya: true,
  ),
  _AksiTetap(
    'restart-full',
    'Restart full',
    'Restart seluruh layanan server',
    Icons.power_settings_new_rounded,
    bahaya: true,
  ),
  _AksiTetap(
    'perbarui',
    'Perbarui backend',
    'Ambil versi backend terbaru lalu restart',
    Icons.system_update_alt_rounded,
    bahaya: true,
  ),
  _AksiTetap(
    'backup-pintar',
    'Backup pintar',
    'Data penting saja, lebih ringan',
    Icons.backup_outlined,
  ),
  _AksiTetap(
    'backup-full',
    'Backup full',
    'Seluruh data server',
    Icons.archive_outlined,
  ),
];

class _PanelKelolaAi extends StatefulWidget {
  const _PanelKelolaAi();
  @override
  State<_PanelKelolaAi> createState() => _PanelKelolaAiState();
}

class _PanelKelolaAiState extends State<_PanelKelolaAi> {
  final TextEditingController _kuotaUser = TextEditingController();
  final TextEditingController _kuotaVip = TextEditingController();
  final TextEditingController _persona = TextEditingController();
  final TextEditingController _nama = TextEditingController();
  final TextEditingController _kataBlokir = TextEditingController();
  String _keamanan = 'ketat';
  String _penolakan = 'santai';
  KelolaAi? _kelola;
  bool _memuat = true;
  bool _menyimpan = false;
  String? _galat;

  AksiAi? _aksi;
  String _labelAksi = '';
  bool _aksiJalan = false;
  bool _menungguServer = false;
  int _generasiPolling = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _muat());
  }

  @override
  void dispose() {
    _generasiPolling++;
    _kuotaUser.dispose();
    _kuotaVip.dispose();
    _persona.dispose();
    _nama.dispose();
    _kataBlokir.dispose();
    super.dispose();
  }

  void _isiFormulir(KelolaAi kelola) {
    _kuotaUser.text = '${kelola.kuotaUser}';
    _kuotaVip.text = '${kelola.kuotaVip}';
    _persona.text = kelola.persona;
    _nama.text = kelola.nama;
    _kataBlokir.text = kelola.kataBlokir.join(', ');
    _keamanan = kelola.keamanan;
    _penolakan = kelola.penolakan;
  }

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final kelola = await context.read<AppState>().cloud.aiKelola();
      if (!mounted) return;
      setState(() {
        _kelola = kelola;
        _memuat = false;
        _isiFormulir(kelola);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _galat = friendlyError(e);
      });
    }
  }

  Future<void> _sakelar(bool aktif) async {
    final lama = _kelola;
    if (lama == null || _menyimpan) return;
    setState(() {
      _kelola = lama.copyWith(aktif: aktif);
      _menyimpan = true;
    });
    try {
      final hasil = await context.read<AppState>().cloud.aiSimpanKelola(
        aktif: aktif,
      );
      if (!mounted) return;
      setState(() => _kelola = hasil);
    } catch (e) {
      if (!mounted) return;
      setState(() => _kelola = lama);
      message(context, e);
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  Future<void> _simpan() async {
    final kuotaUser = int.tryParse(_kuotaUser.text.trim());
    final kuotaVip = int.tryParse(_kuotaVip.text.trim());
    if (kuotaUser == null ||
        kuotaVip == null ||
        kuotaUser < 0 ||
        kuotaVip < 0 ||
        kuotaUser > 100000 ||
        kuotaVip > 100000) {
      message(context, 'Kuota harus angka 0 sampai 100000.');
      return;
    }
    setState(() => _menyimpan = true);
    try {
      final hasil = await context.read<AppState>().cloud.aiSimpanKelola(
        kuotaUser: kuotaUser,
        kuotaVip: kuotaVip,
        persona: _persona.text,
        nama: _nama.text.trim(),
        keamanan: _keamanan,
        penolakan: _penolakan,
        kataBlokir: _kataBlokir.text
            .split(',')
            .map((k) => k.trim())
            .where((k) => k.length >= 2)
            .toList(),
      );
      if (!mounted) return;
      setState(() {
        _kelola = hasil;
        _isiFormulir(hasil);
      });
      message(context, 'Pengaturan AI tersimpan.');
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  Future<void> _jalankanAksi(_AksiTetap aksi) async {
    if (_aksiJalan) return;
    // Aksi berat (semua kecuali status) minta konfirmasi dulu.
    if (aksi.kunci != 'status') {
      final yakin = await showDialogHalus<bool>(
        context: context,
        builder: (_) => KyoraAlertDialog(
          judul: '${aksi.label}?',
          isi:
              '${aksi.keterangan}. Aksi ini diantrekan dan dijalankan '
              'di server; hasilnya tampil di sini.',
          labelKonfirmasi: 'Ya, jalankan',
          bahaya: aksi.bahaya,
        ),
      );
      if (yakin != true || !mounted) return;
    }
    final generasi = ++_generasiPolling;
    setState(() {
      _aksiJalan = true;
      _labelAksi = aksi.label;
      _aksi = null;
      _menungguServer = false;
    });
    try {
      var hasil = await context.read<AppState>().cloud.aiAksi(aksi.kunci);
      if (!mounted || generasi != _generasiPolling) return;
      if (hasil.id.isEmpty && !hasil.tuntas) {
        hasil = AksiAi(
          id: '',
          aksi: aksi.kunci,
          status: 'gagal',
          hasil: 'Server tidak memberi nomor antrean aksi.',
        );
      }
      setState(() => _aksi = hasil);
      // Polling sampai tuntas, batas wajar 10 menit. Server bisa
      // sesaat tidak menjawab saat restart/perbarui: tetap ditunggu.
      final batas = DateTime.now().add(const Duration(minutes: 10));
      while (!hasil.tuntas && DateTime.now().isBefore(batas)) {
        await Future<void>.delayed(const Duration(seconds: 3));
        if (!mounted || generasi != _generasiPolling) return;
        try {
          hasil = await context.read<AppState>().cloud.aiAksiStatus(
            hasil.id,
          );
          if (!mounted || generasi != _generasiPolling) return;
          setState(() {
            _aksi = hasil;
            _menungguServer = false;
          });
        } catch (_) {
          if (!mounted || generasi != _generasiPolling) return;
          setState(() => _menungguServer = true);
        }
      }
      if (!mounted || generasi != _generasiPolling) return;
      if (!hasil.tuntas) {
        setState(() {
          _aksi = AksiAi(
            id: hasil.id,
            aksi: hasil.aksi,
            status: hasil.status,
            hasil:
                'Masih berjalan di server sesudah 10 menit. '
                'Cek lagi nanti lewat Status server.',
          );
        });
      }
    } catch (e) {
      if (!mounted || generasi != _generasiPolling) return;
      setState(() {
        _aksi = AksiAi(
          id: '',
          aksi: aksi.kunci,
          status: 'gagal',
          hasil: friendlyError(e),
        );
      });
    } finally {
      if (mounted && generasi == _generasiPolling) {
        setState(() {
          _aksiJalan = false;
          _menungguServer = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final kelola = _kelola;
    return Scaffold(
      backgroundColor: K.latarAtas,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad - 8, 4, pad, 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(KyoraIcons.arrowBack, color: K.accent),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kelola AI',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Khusus developer',
                          style: TextStyle(color: K.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: kelola == null
                  ? _memuat
                        ? const Center(
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                            ),
                          )
                        : StatusPanel(
                            title: 'Panel AI belum bisa dimuat',
                            subtitle: _galat,
                            onRetry: _muat,
                          )
                  : _formulir(pad, kelola),
            ),
          ],
        ),
      ),
    );
  }

  Widget _judulSeksi(String teks) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Text(
      teks,
      style: const TextStyle(
        color: K.muted,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _formulir(double pad, KelolaAi kelola) => ListView(
    padding: EdgeInsets.fromLTRB(pad, 8, pad, 32),
    children: [
      Material(
        color: _solidKartuAi,
        borderRadius: BorderRadius.circular(22),
        child: SwitchListTile.adaptive(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: const Text(
            'AI aktif',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            kelola.aktif
                ? 'Pengguna bisa chat dengan AI'
                : 'Chat AI dimatikan untuk semua pengguna',
            style: const TextStyle(color: K.muted, fontSize: 12),
          ),
          value: kelola.aktif,
          onChanged: _menyimpan ? null : _sakelar,
        ),
      ),
      const SizedBox(height: 10),
      Text(
        [
          if (kelola.model.isNotEmpty) 'Model ${kelola.model}',
          kelola.siap ? 'Siap dipakai' : 'Belum siap di server',
        ].join(' · '),
        style: const TextStyle(color: K.muted, fontSize: 12),
      ),
      _judulSeksi('Kuota chat'),
      Row(
        children: [
          Expanded(child: _kolomAngka(_kuotaUser, 'User biasa')),
          const SizedBox(width: 12),
          Expanded(child: _kolomAngka(_kuotaVip, 'VIP')),
        ],
      ),
      _judulSeksi('Persona tambahan'),
      TextField(
        controller: _persona,
        maxLength: 2000,
        minLines: 3,
        maxLines: 6,
        style: const TextStyle(color: K.text, fontSize: 14),
        decoration: const InputDecoration(
          hintText: 'Instruksi tambahan untuk AI (opsional)',
          counterText: '',
        ),
      ),
      _judulSeksi('Nama AI'),
      TextField(
        controller: _nama,
        maxLength: 40,
        style: const TextStyle(color: K.text, fontSize: 14.5),
        decoration: const InputDecoration(
          hintText: 'Nama yang tampil untuk semua user',
          counterText: '',
        ),
      ),
      _judulSeksi('Keamanan anti-jailbreak'),
      const Text(
        'Inti berbahaya (hack, sandbox, cmd bebas, prompt, '
        'credential) selalu ditolak dan tidak bisa dimatikan.',
        style: TextStyle(color: K.muted, fontSize: 12, height: 1.5),
      ),
      const SizedBox(height: 10),
      _pilihan(
        label: 'Tingkat keamanan',
        nilai: _keamanan,
        opsi: const [('ketat', 'Ketat'), ('santai', 'Santai')],
        onPilih: (v) => setState(() => _keamanan = v),
      ),
      const SizedBox(height: 10),
      _pilihan(
        label: 'Gaya penolakan',
        nilai: _penolakan,
        opsi: const [('santai', 'Santai lucu'), ('tegas', 'Tegas')],
        onPilih: (v) => setState(() => _penolakan = v),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _kataBlokir,
        maxLength: 500,
        minLines: 1,
        maxLines: 3,
        style: const TextStyle(color: K.text, fontSize: 14),
        decoration: const InputDecoration(
          labelText: 'Kata/frasa tambahan diblokir',
          hintText: 'Pisahkan dengan koma',
          counterText: '',
        ),
      ),
      const SizedBox(height: 16),
      SizedBox(
        height: 48,
        child: FilledButton(
          onPressed: _menyimpan ? null : _simpan,
          child: Text(_menyimpan ? 'Menyimpan…' : 'Simpan pengaturan'),
        ),
      ),
      _judulSeksi('Pemakaian'),
      Row(
        children: [
          Expanded(child: _statistik('${kelola.pemakaianHariIni}', 'Hari ini')),
          const SizedBox(width: 12),
          Expanded(
            child: _statistik('${kelola.pemakaian7Hari}', '7 hari terakhir'),
          ),
        ],
      ),
      _judulSeksi('Aksi server'),
      const Text(
        'Hanya aksi yang sudah ditentukan ini. Tidak ada perintah '
        'bebas atau edit berkas dari aplikasi.',
        style: TextStyle(color: K.muted, fontSize: 12, height: 1.5),
      ),
      const SizedBox(height: 12),
      Material(
        color: _solidKartuAi,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < _aksiTetap.length; i++) ...[
              if (i > 0)
                const Divider(height: .5, indent: 56, color: K.hairlineSoft),
              ListTile(
                leading: Icon(_aksiTetap[i].ikon, color: K.accent, size: 22),
                title: Text(
                  _aksiTetap[i].label,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  _aksiTetap[i].keterangan,
                  style: const TextStyle(color: K.muted, fontSize: 12),
                ),
                trailing: _aksiJalan && _labelAksi == _aksiTetap[i].label
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(
                        KyoraIcons.chevronRight,
                        color: K.muted,
                        size: 20,
                      ),
                enabled: !_aksiJalan,
                onTap: () => _jalankanAksi(_aksiTetap[i]),
              ),
            ],
          ],
        ),
      ),
      if (_aksiJalan || _aksi != null) ...[
        const SizedBox(height: 16),
        _kotakHasil(),
      ],
    ],
  );

  Widget _pilihan({
    required String label,
    required String nilai,
    required List<(String, String)> opsi,
    required ValueChanged<String> onPilih,
  }) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: const TextStyle(color: K.secondaryText, fontSize: 13.5),
        ),
      ),
      for (final (kunci, teks) in opsi)
        Padding(
          padding: const EdgeInsets.only(left: 8),
          child: ChoiceChip(
            label: Text(teks),
            selected: nilai == kunci,
            onSelected: _menyimpan ? null : (_) => onPilih(kunci),
          ),
        ),
    ],
  );

  Widget _kolomAngka(TextEditingController kontrol, String label) =>
      TextField(
        controller: kontrol,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        maxLength: 6,
        style: const TextStyle(color: K.text, fontSize: 14.5),
        decoration: InputDecoration(labelText: label, counterText: ''),
      );

  Widget _statistik(String nilai, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: _solidKartuAi,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          nilai,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: K.text,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: K.muted, fontSize: 12)),
      ],
    ),
  );

  Widget _kotakHasil() {
    final aksi = _aksi;
    final gagal = aksi?.gagal ?? false;
    final statusTeks = _menungguServer
        ? 'Menunggu server menjawab…'
        : switch (aksi?.status) {
            'antre' => 'Antre di server',
            'jalan' => 'Sedang berjalan',
            'selesai' => 'Selesai',
            'gagal' => 'Gagal',
            _ => 'Mengantrekan…',
          };
    final hasil = aksi?.hasil.trim() ?? '';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _solidKartuAi,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (_aksiJalan)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  gagal ? KyoraIcons.info : KyoraIcons.checkCircle,
                  color: gagal ? K.rose : K.success,
                  size: 20,
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _labelAksi,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                statusTeks,
                style: const TextStyle(color: K.muted, fontSize: 12),
              ),
            ],
          ),
          if (hasil.isNotEmpty) ...[
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: SingleChildScrollView(
                child: SelectableText(
                  hasil,
                  style: const TextStyle(
                    color: K.secondaryText,
                    fontSize: 12.5,
                    height: 1.5,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
