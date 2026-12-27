import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/push_service.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/level.dart';
import 'premium_screen.dart';
import 'profile_settings_screen.dart';

/// Halaman Pengaturan (redesign ui-konsisten §8): semua grup daftar
/// kartu [KyoraListGroup]/[KyoraListRow] — label grup 11.5 muted 8 di
/// atas kartu surface1 radius 18, baris min 56 padding 16x12, ikon 20
/// tiap baris, judul 14 SemiBold, subjudul muted maks 2 baris, satu
/// trailing (sakelar / nilai+chevron / chevron), divider sejajar
/// judul, antargrup 16, maks lebar 600 di tengah. Pilihan (aksen,
/// kualitas) membuka sheet dengan centang di yang terpilih. Keluar =
/// destruktif grup sendiri paling bawah + popup konfirmasi.
///
/// Ekstra Flutter dipertahankan: pemilih aksen, sakelar transparansi
/// fondasi (fallback Basic §3.3), dan "Kurangi animasi".
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _pilihAksen(BuildContext context, AppState app) async {
    final pilih = await showKyoraSheet<Aksen>(
      context,
      tinggiMaks: 0.75,
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KyoraSheetHeader(
            judul: 'Aksen warna',
            subjudul: 'Berlaku di seluruh aplikasi',
            ikon: KyoraIcons.star,
            onClose: () => Navigator.pop(sheet),
          ),
          KyoraListGroup(
            jarakBawah: 0,
            baris: [
              for (final a in katalogAksen)
                KyoraListRow(
                  judul: a.nama,
                  ikon: KyoraIcons.star,
                  warnaIkon: a.primaryColor,
                  jenis: KyoraJenisBaris.aksi,
                  trailing: K.aksen.id == a.id
                      ? Icon(
                          KyoraIcons.checkCircle,
                          size: 18,
                          color: K.accentText,
                        )
                      : null,
                  onTap: () => Navigator.pop(sheet, a),
                ),
            ],
          ),
        ],
      ),
    );
    if (pilih != null) {
      await ThemeController.instance.select(
        pilih,
        preferences: app.preferences,
      );
    }
  }

  Future<void> _pilihKualitas(BuildContext context, AppState app) async {
    final pilih = await showKyoraSheet<String>(
      context,
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KyoraSheetHeader(
            judul: 'Kualitas default',
            subjudul: 'Dipakai saat video mulai diputar',
            ikon: KyoraIcons.highQuality,
            onClose: () => Navigator.pop(sheet),
          ),
          KyoraListGroup(
            jarakBawah: 0,
            baris: [
              for (final q in const ['360p', '480p', '720p', '1080p'])
                KyoraListRow(
                  judul: q,
                  ikon: KyoraIcons.highQuality,
                  jenis: KyoraJenisBaris.aksi,
                  trailing: q == app.quality
                      ? Icon(
                          KyoraIcons.checkCircle,
                          size: 18,
                          color: K.accentText,
                        )
                      : null,
                  onTap: () => Navigator.pop(sheet, q),
                ),
            ],
          ),
        ],
      ),
    );
    if (pilih != null) await app.setQuality(pilih);
  }

  Future<void> _konfirmasiKeluar(BuildContext context, AppState app) async {
    if (app.busy) return;
    final ya = await showKyoraDialog<bool>(
      context,
      judul: 'Keluar dari akun?',
      isi:
          'Koleksi dan riwayatmu tetap tersimpan di akun, jadi tidak ada yang hilang. Untuk kembali, kamu perlu masuk lagi dengan Google.',
      labelKonfirmasi: 'Keluar',
      bahaya: true,
    );
    if (ya == true) await app.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user;
    final xp = app.userXp;
    // Status Premium di sini persis Kotlin: premiumUntil saja, bukan
    // premiumAccess (admin/Developer/owner tidak ikut).
    final premiumAktif =
        (user?.premiumUntil ?? 0) > DateTime.now().millisecondsSinceEpoch;
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            pad,
            16,
            pad,
            K.ruangBawahAman + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: K.lebarMaksPengaturan,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (user != null) ...[
                      // Kepala identitas (bukan baris daftar): avatar
                      // tidak ter-clip, satu tombol sekunder Edit.
                      KyoraSurface(
                        level: KyoraSurfaceLevel.surface1,
                        borderRadius: BorderRadius.circular(K.radiusKartu),
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            FramedAvatar(
                              url: user.avatar,
                              size: 56,
                              frameId: user.avatarFrame,
                              userId: user.id,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    user.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: KyoraTeks.judulSeksi,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Ubah foto, nama, dan dekorasi',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: KyoraTeks.caption,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            KyoraTombol(
                              label: 'Edit profil',
                              jenis: KyoraJenisTombol.sekunder,
                              onTap: () => openPage(
                                context,
                                const ProfileSettingsScreen(),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    ListenableBuilder(
                      listenable: ThemeController.instance,
                      builder: (context, _) => KyoraListGroup(
                        label: 'Tampilan',
                        baris: [
                          KyoraListRow(
                            judul: 'Aksen warna',
                            ikon: KyoraIcons.star,
                            jenis: KyoraJenisBaris.pilihan,
                            nilai: K.aksen.nama,
                            onTap: () => _pilihAksen(context, app),
                          ),
                          KyoraListRow(
                            judul: 'Transparansi',
                            subjudul:
                                'Permukaan kaca buram; matikan untuk tampilan solid',
                            ikon: KyoraIcons.brightness6,
                            jenis: KyoraJenisBaris.sakelar,
                            sakelar: ThemeController.instance.transparansi,
                            onSakelar: (v) =>
                                ThemeController.instance.setTransparansi(
                                  v,
                                  preferences: app.preferences,
                                ),
                          ),
                          KyoraListRow(
                            judul: 'Kurangi animasi',
                            subjudul: 'Transisi layar lebih sederhana',
                            ikon: KyoraIcons.speed,
                            jenis: KyoraJenisBaris.sakelar,
                            sakelar: app.reducedMotion,
                            onSakelar: app.setReducedMotion,
                          ),
                        ],
                      ),
                    ),
                    KyoraListGroup(
                      label: 'Pemutaran',
                      baris: [
                        KyoraListRow(
                          judul: 'Kualitas default',
                          ikon: KyoraIcons.highQuality,
                          jenis: KyoraJenisBaris.pilihan,
                          nilai: app.quality,
                          onTap: () => _pilihKualitas(context, app),
                        ),
                        KyoraListRow(
                          judul: 'Gestur layar',
                          subjudul:
                              'Geser untuk kecerahan dan volume, ketuk dua kali untuk lompat 10 detik',
                          ikon: KyoraIcons.playCircle,
                          jenis: KyoraJenisBaris.sakelar,
                          sakelar: app.gestures,
                          onSakelar: app.setGestures,
                        ),
                        KyoraListRow(
                          judul: 'Putar episode berikutnya',
                          subjudul: 'Lanjut otomatis saat video selesai',
                          ikon: KyoraIcons.skipNext,
                          jenis: KyoraJenisBaris.sakelar,
                          sakelar: app.autoplay,
                          onSakelar: app.setAutoplay,
                        ),
                        KyoraListRow(
                          judul: 'Judul bahasa Inggris',
                          subjudul:
                              'Tampilkan judul anime dalam bahasa Inggris bila tersedia',
                          ikon: KyoraIcons.subtitles,
                          jenis: KyoraJenisBaris.sakelar,
                          sakelar: app.englishTitlesPref,
                          onSakelar: app.setEnglishTitles,
                        ),
                      ],
                    ),
                    KyoraListGroup(
                      label: 'Kyora Premium',
                      baris: [
                        KyoraListRow(
                          judul: premiumAktif
                              ? 'Lihat / perpanjang Premium'
                              : 'Beli Premium',
                          subjudul: premiumAktif
                              ? 'Aktif — XP 3×, centang biru'
                              : 'Mulai Rp5.000 / bulan · XP 3×, centang biru',
                          ikon: KyoraIcons.verified,
                          warnaIkon: K.premiumText,
                          onTap: () => openPage(context, const PremiumScreen()),
                        ),
                      ],
                    ),
                    if (xp != null) ...[
                      KartuLevel(
                        xp: (user?.isDeveloper ?? false) ? xpEternal : xp,
                      ),
                      const SizedBox(height: 16),
                    ],
                    KyoraListGroup(
                      label: 'Level & XP',
                      baris: [
                        KyoraListRow(
                          judul: 'Lihat tier dan progres level',
                          subjudul: '100 XP per menit menonton',
                          ikon: KyoraIcons.whatshot,
                          onTap: () => tampilkanPopupLevel(
                            context,
                            (user?.isDeveloper ?? false)
                                ? xpEternal
                                : (xp ?? 0),
                          ),
                        ),
                        KyoraListRow(
                          judul: 'Popup XP',
                          subjudul:
                              'Tampilkan XP yang didapat setelah keluar pemutar',
                          ikon: KyoraIcons.info,
                          jenis: KyoraJenisBaris.sakelar,
                          sakelar: app.popupXp,
                          onSakelar: app.setPopupXp,
                        ),
                        KyoraListRow(
                          judul: 'Animasi naik level',
                          ikon: KyoraIcons.star,
                          jenis: KyoraJenisBaris.sakelar,
                          sakelar: app.popupLevel,
                          onSakelar: app.setPopupLevel,
                        ),
                      ],
                    ),
                    if (user != null)
                      _Privasi(key: ValueKey(user.id), id: user.id),
                    KyoraListGroup(
                      label: 'Notifikasi',
                      baris: [
                        KyoraListRow(
                          judul: 'Notifikasi',
                          subjudul:
                              'Episode baru, balasan komentar, dan pesan pribadi. Obrolan Global tidak termasuk',
                          ikon: KyoraIcons.notif,
                          jenis: KyoraJenisBaris.sakelar,
                          sakelar: app.notificationsEnabled,
                          // Satu sakelar gabungan seperti Kotlin, terikat
                          // izin sistem.
                          onSakelar: (v) => app.setNotificationsEnabled(v),
                        ),
                        if (user != null &&
                            (user.isAdmin || user.isDeveloper) &&
                            PushService.instance.izinDiberikan)
                          KyoraListRow(
                            judul: 'Kirim notifikasi uji',
                            ikon: KyoraIcons.send,
                            jenis: KyoraJenisBaris.aksi,
                            onTap: () async {
                              try {
                                final terkirim =
                                    await app.cloud.kirimNotifikasiUji() > 0;
                                if (!context.mounted) return;
                                tampilkanToastKyora(
                                  context,
                                  terkirim
                                      ? 'Terkirim — cek panel notifikasi HP-mu.'
                                      : 'Belum terkirim. Buka ulang aplikasi dan coba lagi.',
                                  ikon: terkirim
                                      ? KyoraIcons.checkCircle
                                      : KyoraIcons.cloudOff,
                                  warna: terkirim ? K.success : K.warning,
                                );
                              } catch (_) {
                                if (!context.mounted) return;
                                tampilkanToastKyora(
                                  context,
                                  'Server tidak terjangkau. Coba lagi nanti.',
                                  ikon: KyoraIcons.cloudOff,
                                  warna: K.warning,
                                );
                              }
                            },
                          ),
                      ],
                    ),
                    if (!PushService.instance.izinDiberikan) ...[
                      KyoraBannerRingkas(
                        ikon: KyoraIcons.notif,
                        judul: 'Izin notifikasi belum diberikan',
                        pesan: 'Nyalakan sakelar untuk memintanya.',
                        warna: K.warning,
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (user != null)
                      KyoraListGroup(
                        jarakBawah: 0,
                        baris: [
                          KyoraListRow(
                            judul: 'Keluar',
                            ikon: KyoraIcons.logout,
                            jenis: KyoraJenisBaris.merusak,
                            onTap: () => _konfirmasiKeluar(context, app),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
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
    return KyoraListGroup(
      label: 'Privasi',
      baris: [
        if (publik != null)
          KyoraListRow(
            judul: 'Aktivitas publik',
            subjudul: publik
                ? 'Orang lain bisa melihat komentar dan riwayat tontonmu'
                : 'Hanya kamu yang bisa melihat komentar dan riwayat tontonmu',
            ikon: KyoraIcons.lock,
            jenis: KyoraJenisBaris.sakelar,
            sakelar: publik,
            onSakelar: _sibuk ? null : _ubah,
          )
        else if (_galat == null)
          const KyoraListRow(
            judul: 'Aktivitas publik',
            subjudul: 'Memuat…',
            ikon: KyoraIcons.lock,
            jenis: KyoraJenisBaris.info,
          )
        else
          KyoraListRow(
            judul: 'Coba lagi',
            subjudul: _galat,
            ikon: KyoraIcons.refresh,
            warnaIkon: K.dangerText,
            jenis: KyoraJenisBaris.aksi,
            onTap: _muat,
          ),
        if (_galat != null && publik != null)
          KyoraListRow(
            judul: 'Gagal menyimpan',
            subjudul: 'Coba lagi.',
            ikon: KyoraIcons.info,
            warnaIkon: K.dangerText,
            jenis: KyoraJenisBaris.info,
          ),
      ],
    );
  }
}
