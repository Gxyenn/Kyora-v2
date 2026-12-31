import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/ai_kyora.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_screen.dart';

/// Chat AI Kyora: tanya-jawab dengan AI lokal di server sendiri.
/// Riwayat hanya sesi ini (state halaman), dikirim maks 12 pesan
/// terakhir. Panel kelola hanya muncul untuk developer.
class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key});
  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  static const _saran = [
    'Cari anime action yang seru',
    'Anime apa yang tayang hari ini?',
    'Rekomendasi anime buat ditonton malam ini',
  ];
  static const _maksInput = 1000;

  final TextEditingController _input = TextEditingController();
  final ScrollController _gulir = ScrollController();
  final List<PesanAi> _pesan = [];
  StatusAi? _status;
  bool _memuatStatus = true;
  bool _mengirim = false;
  String? _galatStatus;
  String? _galatKirim;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _muatStatus());
  }

  @override
  void dispose() {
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
      final status = await context.read<AppState>().cloud.aiStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
        _memuatStatus = false;
        _galatStatus = null;
      });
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
      _input.clear();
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
    _keBawah();
    try {
      final hasil = await context.read<AppState>().cloud.aiChat(_pesan);
      if (!mounted) return;
      setState(() {
        if (hasil.balasan.isEmpty) {
          _galatKirim = 'AI belum memberi balasan. Coba lagi.';
        } else {
          _pesan.add(PesanAi.assistant(hasil.balasan, hasil: hasil.hasil));
        }
        _status = _status?.copyWith(kuota: hasil.kuota);
      });
    } catch (e) {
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

  Future<void> _bukaPanel() async {
    await openPage(context, const _PanelKelolaAi());
    if (mounted) unawaited(_muatStatus(senyap: true));
  }

  String get _subjudul {
    final status = _status;
    if (status == null) return 'Asisten Kyora';
    final kuota = status.developer && status.kuota.tanpaBatas
        ? 'Tanpa batas (Developer)'
        : 'Kuota ${status.kuota.label.toLowerCase()}';
    return status.model.isEmpty ? kuota : '${status.model} · $kuota';
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final status = _status;
    return Scaffold(
      backgroundColor: Colors.transparent,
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
                          'Chat AI',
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
    if (status == null) {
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
    if (_pesan.isEmpty && !_mengirim) return _keadaanAwal(pad, status);
    return ListView.builder(
      controller: _gulir,
      padding: EdgeInsets.fromLTRB(pad, 12, pad, 8),
      itemCount: _pesan.length + (_mengirim ? 1 : 0),
      itemBuilder: (context, i) {
        if (i >= _pesan.length) return const _IndikatorMengetik();
        return _Gelembung(_pesan[i]);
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
                color: K.pilihanBrush,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.auto_awesome_rounded,
                color: K.accent,
                size: 30,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Halo, mau tanya apa?',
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
                        ? 'Halo Developer! Tanya anime/jadwal, atau perintah '
                              'kelola langsung: "status server", "cari user …", '
                              '"backup pintar". Ketik "bantuan kelola" buat daftarnya.'
                        : 'Tanya soal anime, jadwal tayang, atau rekomendasi '
                              'tontonan. Jawaban AI bisa saja keliru.')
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
                color: K.surface,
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
                color: K.rose.withValues(alpha: .12),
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
                  color: sendiri ? K.chatBubbleSendiri : K.chatBubbleLain,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(20),
                    topRight: const Radius.circular(20),
                    bottomLeft: Radius.circular(sendiri ? 20 : 6),
                    bottomRight: Radius.circular(sendiri ? 6 : 20),
                  ),
                ),
                child: SelectableText(
                  pesan.content,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 14.5,
                    height: 1.45,
                  ),
                ),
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
      color: K.surface,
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
                          color: K.pilihanBrush,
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
                            color: K.pilihanBrush,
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

/// Tiga titik berdenyut halus selagi AI menyusun balasan.
class _IndikatorMengetik extends StatefulWidget {
  const _IndikatorMengetik();
  @override
  State<_IndikatorMengetik> createState() => _IndikatorMengetikState();
}

class _IndikatorMengetikState extends State<_IndikatorMengetik>
    with SingleTickerProviderStateMixin {
  late final AnimationController _kontrol = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _kontrol.stop();
      _kontrol.value = .5;
    } else if (!_kontrol.isAnimating) {
      _kontrol.repeat();
    }
  }

  @override
  void dispose() {
    _kontrol.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: const BoxDecoration(
          color: K.chatBubbleLain,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
            bottomLeft: Radius.circular(6),
            bottomRight: Radius.circular(20),
          ),
        ),
        child: AnimatedBuilder(
          animation: _kontrol,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 5),
                Opacity(
                  opacity:
                      .3 +
                      .7 *
                          math
                              .sin(
                                ((_kontrol.value - i * .16) % 1) * math.pi,
                              )
                              .clamp(0, 1),
                  child: const SizedBox(
                    width: 7,
                    height: 7,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: K.muted,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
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
    super.dispose();
  }

  void _isiFormulir(KelolaAi kelola) {
    _kuotaUser.text = '${kelola.kuotaUser}';
    _kuotaVip.text = '${kelola.kuotaVip}';
    _persona.text = kelola.persona;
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
      backgroundColor: Colors.transparent,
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
        color: K.surface,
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
        color: K.surface,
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
      color: K.surface,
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
        color: K.surface,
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
