import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/system_controls.dart';
import '../../data/push_service.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/warna_nama.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/cahaya_soft.dart';
import '../widgets/common.dart';
import '../widgets/ikon_atur.dart';
import '../widgets/level.dart';
import '../widgets/mode_sheet.dart';
import 'backup_screen.dart';
import 'feedback_screen.dart';
import 'global_chat_screen.dart';
import 'onboarding_screen.dart';
import 'panel_trx_screen.dart';
import 'premium_screen.dart';
import 'profile_settings_screen.dart';
import 'system_screen.dart';

const Color _permukaan = Color(0x0DFFFFFF);
const Color _isian = Color(0x0AFFFFFF);

/// Halaman Pengaturan: daftar ringkas berikon; rincian tiap bagian (termasuk
/// pilihan warna) baru muncul di lembar bawah saat barisnya diketuk.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _sheet(
    BuildContext context,
    AturIkon ikon,
    String judul,
    String keterangan,
    List<Widget> Function(BuildContext, AppState) isi,
  ) {
    showKyoraSheet<void>(
      context,
      tinggiMaks: 0.85,
      builder: (sheet) {
        final app = sheet.watch<AppState>();
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Kepala(ikon: ikon, judul: judul, keterangan: keterangan),
            ...isi(sheet, app),
          ],
        );
      },
    );
  }

  Future<void> _pilihWarna(
    BuildContext sheet,
    AppState app,
    Aksen aksen,
  ) async {
    final navigator = Navigator.of(sheet);
    if (K.aksen.id == aksen.id) {
      navigator.pop();
      return;
    }
    await ThemeController.instance.select(aksen, preferences: app.preferences);
    permintaanMuatUlang.value++;
  }

  Future<void> _sinkron(BuildContext context) async {
    final app = context.read<AppState>();
    final pesan = ScaffoldMessenger.of(context);
    pesan.showSnackBar(const SnackBar(content: Text('Menyinkronkan…')));
    await app.sync();
    pesan
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            app.syncError ?? 'Koleksi dan riwayat sudah diperbarui.',
          ),
        ),
      );
  }

  Future<void> _gantiMode(BuildContext context) async {
    final app = context.read<AppState>();
    final pilih = await pilihMode(context, app.contentMode);
    if (pilih != null) await app.setContentMode(pilih);
  }

  /// Pintu masuk Pengumuman yang selalu ada untuk Developer/admin —
  /// banner Beranda hilang saat belum ada pesan, menu ini tidak.
  /// Room diambil segar dari server (server membuatnya bila belum ada),
  /// lalu dibuka langsung untuk menulis.
  Future<void> _bukaPengumuman(BuildContext context) async {
    final app = context.read<AppState>();
    try {
      final rooms = await app.cloud.globalRooms();
      if (!context.mounted) return;
      final room = rooms.where((r) => r.isAnnouncement).firstOrNull;
      if (room == null) {
        message(
          context,
          'Room Pengumuman tidak ditemukan atau sedang ditutup.',
        );
        return;
      }
      await openPage(
        context,
        GlobalChatScreen(roomId: room.id),
        ringan: true,
      );
    } catch (e) {
      if (context.mounted) message(context, e);
    }
  }

  Future<void> _bersihkanCache(BuildContext context) async {
    final app = context.read<AppState>();
    final pesan = ScaffoldMessenger.of(context);
    await app.catalog.clearCache();
    pesan.showSnackBar(
      const SnackBar(content: Text('Cache katalog sudah dibersihkan.')),
    );
  }

  /// Sheet informasi aplikasi — port `AppInfoSheet` Kotlin: baris info,
  /// tautan sosial pemilik dari remote config ("Ikuti Kyora", hanya bila
  /// diisi), dan catatan hukum singkat.
  void _showAppInfo(BuildContext context) {
    final social = context.read<AppState>().remoteConfig?.social;
    showKyoraSheet<void>(
      context,
      tinggiMaks: 0.8,
      builder: (sheetCtx) {
        const rows = [
          (KyoraIcons.info, 'Versi', AppConfig.appVersion),
          (KyoraIcons.person, 'Pengembang', 'Gxyenn'),
          (KyoraIcons.accountCircle, 'Masuk dengan', 'Akun Google'),
          (KyoraIcons.bookmark, 'Koleksi', 'Tersimpan di akunmu'),
        ];
        Widget baris(
          IconData ikon,
          String label,
          String? nilai, [
          VoidCallback? onTap,
        ]) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: K.card,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(ikon, size: 18, color: K.accent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: nilai == null ? K.text : K.muted,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (nilai != null)
                      Text(
                        nilai,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    else
                      const Icon(
                        KyoraIcons.chevronRight,
                        size: 18,
                        color: K.muted,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KyoraSheetHeader(
              judul: 'Tentang Kyora',
              subjudul: 'Nonton dan baca di Android',
              ikon: KyoraIcons.info,
              onClose: () => Navigator.pop(sheetCtx),
            ),
            for (final r in rows) baris(r.$1, r.$2, r.$3),
            if (social != null && !social.isEmpty) ...[
              const SizedBox(height: 6),
              const Text(
                'Ikuti Kyora',
                style: TextStyle(
                  color: K.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              for (final tautan in social.entries)
                baris(
                  KyoraIcons.openInNew,
                  tautan.title,
                  null,
                  () => SystemControls.openUrl(tautan.url),
                ),
            ],
            const SizedBox(height: 6),
            const Text(
              'Seluruh video dialirkan langsung ke aplikasi. Aplikasi ini tidak menyimpan atau meng-host konten apa pun.',
              style: TextStyle(
                color: K.muted,
                fontSize: 10.5,
                height: 15 / 10.5,
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user;
    // Status Premium di sini persis Kotlin: premiumUntil saja,
    // bukan premiumAccess (admin/Developer/owner tidak ikut).
    final premiumAktif =
        (user?.premiumUntil ?? 0) > DateTime.now().millisecondsSinceEpoch;
    final xp = (user?.isDeveloper ?? false) ? xpEternal : app.userXp;
    final isStaff =
        user != null && (user.isAdmin || user.isDeveloper || user.isOwner);
    final isOwner = user != null && AppConfig.isOwner(user.email);
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 120),
          children: [
            if (user != null)
              Material(
                color: _permukaan,
                borderRadius: BorderRadius.circular(28),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(14),
                  leading: FramedAvatar(
                    url: user.avatar,
                    size: 56,
                    frameId: user.avatarFrame,
                    userId: user.id,
                  ),
                  title: NamaWarna(
                    user.name,
                    id: idWarnaNama(user.avatarFrame),
                    cadangan: K.text,
                    ukuran: 16,
                  ),
                  subtitle: const Text('Ubah foto, nama, dan hiasan'),
                  trailing: const Icon(KyoraIcons.chevronRight),
                  onTap: () => openPage(context, const ProfileSettingsScreen()),
                ),
              ),
            _Kelompok('TAMPILAN & PEMUTARAN', [
              _Baris(
                ikon: AturIkon.warna,
                judul: 'Warna aplikasi',
                keterangan: K.aksen.nama,
                ekor: CircleAvatar(radius: 9, backgroundColor: K.accent),
                onTap: () => _sheet(
                  context,
                  AturIkon.warna,
                  'Warna aplikasi',
                  'Aplikasi dimuat ulang otomatis setelah dipilih',
                  (sheet, app) => [
                    LayoutBuilder(
                      builder: (_, batas) => Wrap(
                        runSpacing: 14,
                        children: [
                          for (final a in katalogAksen)
                            SizedBox(
                              width: batas.maxWidth / 3,
                              child: _PilihanAksen(
                                aksen: a,
                                terpilih: K.aksen.id == a.id,
                                onTap: () => _pilihWarna(sheet, app, a),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _Baris(
                ikon: AturIkon.kualitas,
                judul: 'Kualitas video',
                keterangan: app.quality,
                onTap: () => _sheet(
                  context,
                  AturIkon.kualitas,
                  'Kualitas video',
                  'Dipakai saat video mulai diputar',
                  (_, app) => [
                    Row(
                      children: [
                        for (final q in const ['360p', '480p', '720p', '1080p'])
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: Material(
                                color: q == app.quality ? K.accent : _isian,
                                borderRadius: BorderRadius.circular(16),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () => app.setQuality(q),
                                  child: SizedBox(
                                    height: 52,
                                    child: Center(
                                      child: Text(
                                        q,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              _Baris(
                ikon: AturIkon.gestur,
                judul: 'Gestur & pemutar',
                keterangan: 'Usap layar, putar otomatis, animasi',
                onTap: () => _sheet(
                  context,
                  AturIkon.gestur,
                  'Gestur & pemutar',
                  'Kendali saat menonton',
                  (_, app) => [
                    _Sakelar(
                      'Gestur layar',
                      'Usap untuk kecerahan dan volume, ketuk dua kali '
                          'untuk lompat 10 detik',
                      app.gestures,
                      app.setGestures,
                    ),
                    _Sakelar(
                      'Putar episode berikutnya',
                      'Lanjut otomatis saat video selesai',
                      app.autoplay,
                      app.setAutoplay,
                    ),
                    _Sakelar(
                      'Judul bahasa Inggris',
                      'Tampilkan judul anime dalam bahasa Inggris bila '
                          'tersedia',
                      app.englishTitlesPref,
                      app.setEnglishTitles,
                    ),
                    _Sakelar(
                      'Kurangi animasi',
                      'Mode ringan: salju, bingkai dan efek bergerak '
                          'dimatikan, transisi jadi pudar singkat',
                      app.reducedMotion,
                      app.setReducedMotion,
                    ),
                  ],
                ),
              ),
            ]),
            _Kelompok('AKUN', [
              _Baris(
                ikon: AturIkon.premium,
                judul: 'Kyora VIP',
                keterangan: premiumAktif
                    ? 'Aktif: 3× XP, centang biru'
                    : 'Mulai Rp5.000 / bulan',
                onTap: () => openPage(context, const PremiumScreen()),
              ),
              _Baris(
                ikon: AturIkon.level,
                judul: 'Level & XP',
                keterangan: xp == null
                    ? '100 XP per menit menonton'
                    : 'Level ${levelDariXp(xp)}',
                onTap: () => _sheet(
                  context,
                  AturIkon.level,
                  'Level & XP',
                  '100 XP per menit menonton, 1.000 XP per level',
                  (sheet, app) => [
                    if (xp != null) ...[
                      KartuLevel(xp: xp),
                      const SizedBox(height: 10),
                    ],
                    _Sakelar(
                      'Popup XP',
                      'Tampilkan XP yang didapat setelah keluar dari pemutar',
                      app.popupXp,
                      app.setPopupXp,
                    ),
                    _Sakelar(
                      'Animasi naik level',
                      'Perayaan saat levelmu naik',
                      app.popupLevel,
                      app.setPopupLevel,
                    ),
                  ],
                ),
              ),
              if (user != null)
                _Baris(
                  ikon: AturIkon.privasi,
                  judul: 'Privasi',
                  keterangan: 'Atur yang bisa dilihat orang lain',
                  onTap: () => _sheet(
                    context,
                    AturIkon.privasi,
                    'Privasi',
                    'Atur yang bisa dilihat orang lain di profilmu',
                    (_, _) => [_Privasi(key: ValueKey(user.id), id: user.id)],
                  ),
                ),
              _Baris(
                ikon: AturIkon.notif,
                judul: 'Notifikasi',
                keterangan: app.notificationsEnabled ? 'Aktif' : 'Mati',
                onTap: () => _sheet(
                  context,
                  AturIkon.notif,
                  'Notifikasi',
                  'Kabar Kyora di notifikasi HP',
                  (sheet, app) => [
                    _Sakelar(
                      'Notifikasi',
                      'Episode baru, balasan komentar, dan pesan pribadi. '
                          'Chat Global tidak termasuk',
                      app.notificationsEnabled,
                      // Satu sakelar gabungan seperti Kotlin, terikat izin.
                      (v) => app.setNotificationsEnabled(v),
                    ),
                    if (app.notificationsEnabled) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(4, 4, 4, 8),
                        child: Text(
                          'Kabar episode/chapter baru dari bookmark',
                          style: TextStyle(color: K.muted, fontSize: 12),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final m in AppState.semuaModeNotif)
                              FilterChip(
                                label: Text(
                                  '${m[0].toUpperCase()}${m.substring(1)}',
                                ),
                                selected: app.modeNotif.contains(m),
                                shape: const StadiumBorder(),
                                onSelected: (v) => app.setModeNotif(m, v),
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (!PushService.instance.izinDiberikan)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text(
                          'Izin notifikasi belum diberikan. Nyalakan sakelar '
                          'untuk memintanya.',
                          style: TextStyle(color: K.rose, fontSize: 11),
                        ),
                      ),
                    if (user != null &&
                        (user.isAdmin || user.isDeveloper) &&
                        PushService.instance.izinDiberikan)
                      _Aksi('Kirim notifikasi uji', () async {
                        final pesan = ScaffoldMessenger.of(context);
                        String hasil;
                        try {
                          hasil = await app.cloud.kirimNotifikasiUji() > 0
                              ? 'Terkirim — cek panel notifikasi HP-mu.'
                              : 'Belum terkirim. Buka ulang aplikasi lalu coba lagi.';
                        } catch (_) {
                          hasil = 'Server tidak terjangkau. Coba lagi nanti.';
                        }
                        pesan.showSnackBar(SnackBar(content: Text(hasil)));
                      }),
                  ],
                ),
              ),
            ]),
            if (isStaff || isOwner)
              _Kelompok('PENGELOLAAN', [
                _Baris(
                  ikon: AturIkon.pengumuman,
                  judul: 'Pengumuman',
                  keterangan: 'Tulis kabar resmi untuk semua pengguna',
                  onTap: () => _bukaPengumuman(context),
                ),
                if (isOwner)
                  _Baris(
                    ikon: AturIkon.transaksi,
                    judul: 'Panel Transaksi',
                    keterangan: 'Verifikasi VIP',
                    onTap: () => openPage(context, const PanelTrxScreen()),
                  ),
                if (isStaff)
                  _Baris(
                    ikon: AturIkon.masukan,
                    judul: 'Masukan pengguna',
                    keterangan: 'Saran & laporan bug',
                    onTap: () => openPage(context, const SystemScreen()),
                  ),
                if (isStaff || isOwner)
                  _Baris(
                    ikon: AturIkon.backup,
                    judul: 'Backup',
                    keterangan: 'Backup server ke Google Drive',
                    onTap: () => openPage(context, const BackupScreen()),
                  ),
              ]),
            _Kelompok('APLIKASI', [
              if (user != null) ...[
                _Baris(
                  ikon: AturIkon.mode,
                  judul: 'Ganti mode',
                  keterangan: 'Pindah jenis konten',
                  onTap: () => _gantiMode(context),
                ),
                _Baris(
                  ikon: AturIkon.sinkron,
                  judul: 'Sinkron akun',
                  keterangan: 'Tarik ulang koleksi & riwayat',
                  onTap: () => _sinkron(context),
                ),
              ],
              _Baris(
                ikon: AturIkon.cache,
                judul: 'Bersihkan cache',
                keterangan: 'Kosongkan cache gambar & data',
                onTap: () => _bersihkanCache(context),
              ),
              _Baris(
                ikon: AturIkon.masukan,
                judul: 'Kirim masukan',
                keterangan: 'Lapor bug atau saran fitur',
                onTap: () => openPage(context, const FeedbackScreen()),
              ),
              _Baris(
                ikon: AturIkon.kebijakan,
                judul: 'Kebijakan privasi',
                keterangan: 'Cara Kyora menjaga datamu',
                onTap: () => showPrivacySheet(context),
              ),
              _Baris(
                ikon: AturIkon.info,
                judul: 'Tentang aplikasi',
                keterangan: 'Versi dan info Kyora',
                onTap: () => _showAppInfo(context),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _Privasi extends StatefulWidget {
  const _Privasi({super.key, required this.id});

  final String id;

  @override
  State<_Privasi> createState() => _PrivasiState();
}

class _PrivasiState extends State<_Privasi> {
  bool? _publik;
  bool _sibuk = false;
  String? _galat;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() => _galat = null);
    try {
      final a = await context.read<AppState>().cloud.profileActivity(widget.id);
      if (mounted) setState(() => _publik = a.isPublic);
    } catch (_) {
      if (mounted) setState(() => _galat = 'Gagal memuat pengaturan privasi.');
    }
  }

  Future<void> _ubah(bool baru) async {
    setState(() {
      _publik = baru;
      _sibuk = true;
      _galat = null;
    });
    try {
      await context.read<AppState>().cloud.setActivityPublic(baru);
    } catch (_) {
      if (mounted) {
        setState(() {
          _publik = !baru;
          _galat = 'Gagal menyimpan. Coba lagi.';
        });
      }
    }
    if (mounted) setState(() => _sibuk = false);
  }

  @override
  Widget build(BuildContext context) {
    final publik = _publik;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (publik != null)
          _Sakelar(
            'Aktivitas publik',
            publik
                ? 'Orang lain bisa melihat komentar dan riwayat tontonmu'
                : 'Hanya kamu yang bisa melihat komentar dan riwayat tontonmu',
            publik,
            _sibuk ? null : _ubah,
          )
        else if (_galat == null)
          const Text('Memuat…', style: TextStyle(color: K.muted, fontSize: 12))
        else
          _Aksi('Coba lagi', _muat),
        if (_galat != null)
          Text(_galat!, style: const TextStyle(color: K.rose, fontSize: 11)),
      ],
    );
  }
}

class _PilihanAksen extends StatelessWidget {
  const _PilihanAksen({
    required this.aksen,
    required this.terpilih,
    required this.onTap,
  });

  final Aksen aksen;
  final bool terpilih;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: terpilih,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Column(
        children: [
          // Cahaya mengikuti warna aksen; terpilih lebih terasa.
          CahayaSoft(
            warna: aksen.primaryColor,
            intensitas: terpilih ? .85 : .5,
            sebaran: 10,
            child: Container(
              width: 52,
              height: 52,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: terpilih ? Colors.white : Colors.transparent,
                  width: 2,
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [aksen.primaryColor, Color(aksen.actionFrom)],
                  ),
                ),
                child: terpilih
                    ? const Icon(Icons.check_rounded, color: Colors.white)
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            aksen.nama,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}

class _Kelompok extends StatelessWidget {
  const _Kelompok(this.judul, this.baris);

  final String judul;
  final List<Widget> baris;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 20, 6, 8),
        child: Text(
          judul,
          style: const TextStyle(
            color: K.muted,
            fontSize: 11.5,
            letterSpacing: 1.4,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      Material(
        color: _permukaan,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Column(children: baris),
      ),
    ],
  );
}

/// Lencana ikon miring lembut di belakang ikon gambar sendiri.
class _LencanaIkon extends StatelessWidget {
  const _LencanaIkon(this.ikon);

  final AturIkon ikon;

  // Cahaya aksen sangat samar, sama di semua baris menu.
  @override
  Widget build(BuildContext context) => CahayaSoft(
    warna: K.accent,
    intensitas: .45,
    sebaran: 10,
    child: SizedBox.square(
      dimension: 46,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: -0.2,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    K.accent.withValues(alpha: .38),
                    K.accent.withValues(alpha: .08),
                  ],
                ),
              ),
            ),
          ),
          KyoraAturIcon(ikon),
        ],
      ),
    ),
  );
}

class _Baris extends StatelessWidget {
  const _Baris({
    required this.ikon,
    required this.judul,
    required this.keterangan,
    required this.onTap,
    this.ekor,
  });

  final AturIkon ikon;
  final String judul, keterangan;
  final VoidCallback onTap;
  final Widget? ekor;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    leading: _LencanaIkon(ikon),
    title: Text(
      judul,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    ),
    subtitle: Text(
      keterangan,
      style: const TextStyle(color: K.muted, fontSize: 12),
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (ekor != null) ...[ekor!, const SizedBox(width: 8)],
        const Icon(KyoraIcons.chevronRight, color: K.muted, size: 18),
      ],
    ),
    onTap: onTap,
  );
}

class _Kepala extends StatelessWidget {
  const _Kepala({
    required this.ikon,
    required this.judul,
    required this.keterangan,
  });

  final AturIkon ikon;
  final String judul, keterangan;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      children: [
        _LencanaIkon(ikon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                judul,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                keterangan,
                style: const TextStyle(color: K.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Sakelar extends StatelessWidget {
  const _Sakelar(this.judul, this.keterangan, this.aktif, this.onChanged);

  final String judul, keterangan;
  final bool aktif;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: _isian,
      borderRadius: BorderRadius.circular(22),
      child: SwitchListTile.adaptive(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          judul,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          keterangan,
          style: const TextStyle(color: K.muted, fontSize: 12),
        ),
        value: aktif,
        onChanged: onChanged,
      ),
    ),
  );
}

class _Aksi extends StatelessWidget {
  const _Aksi(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: _isian,
    borderRadius: BorderRadius.circular(22),
    child: ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(label),
      trailing: const Icon(KyoraIcons.chevronRight, color: K.muted),
      onTap: onTap,
    ),
  );
}
