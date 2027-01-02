import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../screens/afinitas_screen.dart';
import '../screens/chat_manager_screen.dart';
import '../screens/clan_screen.dart';
import '../screens/kyroom_screen.dart';
import '../screens/profile_screen.dart' show CollectionScreen;
import '../theme.dart';
import 'avatar_frame.dart';
import 'cahaya_soft.dart';
import 'common.dart';
import 'ikon_kyora.dart';
import 'lencana_vip.dart';
import 'level.dart';
import 'profile_backdrop.dart';
import 'tag_user.dart';
import 'verified_badge.dart';
import 'warna_nama.dart';

const Color _permukaan = Color(0x14FFFFFF);
const Color _pil = Color(0x14FFFFFF);

/// Tombol di atas sampul dibuat lebih gelap supaya tetap terbaca.
const Color _pilSampul = Color(0x66000000);

/// Saran @username dari nama: hanya a-z dan angka, 3 sampai 20 karakter.
String saranHandle(String nama) {
  var s = nama.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  if (s.length < 3) s = 'nakama$s';
  return s.length > 20 ? s.substring(0, 20) : s;
}

/// Kartu identitas: tombol atas, avatar, nama, email, Premium, dan
/// ajakan klaim @username.
class KartuIdentitas extends StatefulWidget {
  const KartuIdentitas({
    super.key,
    required this.user,
    required this.onLihat,
    required this.onEdit,
    required this.onPengaturan,
    required this.onPremium,
    required this.onAturHandle,
  });

  final UserProfile user;
  final VoidCallback onLihat, onEdit, onPengaturan, onPremium, onAturHandle;

  @override
  State<KartuIdentitas> createState() => _KartuIdentitasState();
}

class _KartuIdentitasState extends State<KartuIdentitas> {
  @override
  void initState() {
    super.initState();
    _muatLencana();
  }

  /// Balasan profil publik sekaligus mengisi lencana clan milik sendiri.
  Future<void> _muatLencana() async {
    try {
      await context.read<AppState>().cloud.publicProfile(widget.user.id);
    } catch (_) {
      // Lencana opsional; kartu tetap tampil tanpanya.
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final app = context.read<AppState>();
    final warnaLencana = warnaCentang(
      developer: user.isDeveloper,
      admin: user.isAdmin,
      premium: user.isPremium,
      tag: user.tag,
      devTagStyle: user.devTagStyle,
      adminTagStyle: user.adminTagStyle,
    );
    final developer = user.isDeveloper || AppConfig.isOwner(user.email);

    final isi = Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _TombolPil(
                    ikon: IkonKyora.profil,
                    label: 'Lihat Profile',
                    onTap: widget.onLihat,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _TombolPil(
                ikon: IkonKyora.pensil,
                label: 'Edit',
                onTap: widget.onEdit,
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'Pengaturan',
                onPressed: widget.onPengaturan,
                style: IconButton.styleFrom(backgroundColor: _pilSampul),
                icon: const GambarIkonKyora(IkonKyora.gerigi, size: 22),
              ),
            ],
          ),
          const SizedBox(height: 56),
          Center(
            child: FramedAvatar(
              url: user.avatar,
              size: 120,
              frameId: user.avatarFrame,
              badgeColor: warnaLencana,
              userId: user.id,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: NamaWarna(
                  user.name,
                  id: idWarnaNama(user.avatarFrame),
                  cadangan: K.text,
                  ukuran: 24,
                  fontWeight: FontWeight.w800,
                  textAlign: TextAlign.center,
                ),
              ),
              if (warnaLencana != null) ...[
                const SizedBox(width: 6),
                CentangUser(
                  warna: warnaLencana,
                  ukuran: 19,
                  bingkai: bingkaiCentangUntuk(
                    developer: user.isDeveloper,
                    admin: user.isAdmin,
                    tag: user.tag,
                    devTagStyle: user.devTagStyle,
                    adminTagStyle: user.adminTagStyle,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          // Peran, clan, dan level; ketuk untuk membuka detailnya.
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 5,
            runSpacing: 4,
            children: [
              LencanaPeranUser(
                developer: developer,
                admin: user.isAdmin,
                tag: user.tag,
                devTagStyle: user.devTagStyle,
                adminTagStyle: user.adminTagStyle,
                fontSize: 11,
                tampilkanSemua: true,
              ),
              LencanaLevelUser(
                cloud: app.cloud,
                userId: user.id,
                developer: developer,
              ),
            ],
          ),
          if (user.publicId.isNotEmpty || user.handle.isNotEmpty) ...[
            const SizedBox(height: 8),
            // Ketuk untuk menyalin.
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                if (user.publicId.isNotEmpty)
                  _ChipSalin('ID ${user.publicId}', salin: user.publicId),
                if (user.handle.isNotEmpty)
                  _ChipSalin('@${user.handle}', salin: '@${user.handle}'),
              ],
            ),
          ],
          const Divider(height: 24, thickness: 1, color: K.hairline),
          _KartuPremium(user: user, onTap: widget.onPremium),
          if (user.handle.isEmpty) ...[
            const SizedBox(height: 12),
            _KartuKlaim(user: user, onAtur: widget.onAturHandle),
          ],
        ],
      ),
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _permukaan,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Stack(
        children: [
          // Sampul (background profil) di belakang tombol dan foto.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 210,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (kotak) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Colors.white, Colors.transparent],
                stops: [0, .6, 1],
              ).createShader(kotak),
              child: ProfileBackdrop(
                url: user.background,
                blur: user.backgroundBlur,
                type: user.backgroundType,
                scale: user.backgroundScale,
                shiftX: user.backgroundShiftX,
                shiftY: user.backgroundShiftY,
              ),
            ),
          ),
          isi,
        ],
      ),
    );
  }
}

class _ChipSalin extends StatelessWidget {
  const _ChipSalin(this.label, {required this.salin});
  final String label, salin;

  @override
  Widget build(BuildContext context) => Material(
    color: _pil,
    borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: salin));
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Disalin')));
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          label,
          style: const TextStyle(
            color: K.muted,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}

class _TombolPil extends StatelessWidget {
  const _TombolPil({
    required this.ikon,
    required this.label,
    required this.onTap,
  });
  final IkonKyora ikon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: _pilSampul,
    shape: const StadiumBorder(),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        // Di layar sempit atau font besar, isi mengecil alih-alih meluap.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GambarIkonKyora(ikon, size: 19),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _KartuPremium extends StatelessWidget {
  const _KartuPremium({required this.user, required this.onTap});
  final UserProfile user;
  final VoidCallback onTap;

  static const _bulan = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', //
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des', //
  ];

  @override
  Widget build(BuildContext context) {
    final aktif = user.isPremium;
    final sampai = user.premiumUntil;
    final habis = !aktif && sampai > 0;
    final judul = aktif
        ? 'VIP aktif'
        : habis
        ? 'VIP sudah habis'
        : 'Kyora VIP';
    var keterangan = aktif ? 'Semua fitur terbuka' : 'Mulai Rp5.000';
    if (sampai > 0) {
      final t = DateTime.fromMillisecondsSinceEpoch(sampai);
      final jam = t.hour.toString().padLeft(2, '0');
      final menit = t.minute.toString().padLeft(2, '0');
      keterangan =
          '${aktif ? 'Sampai' : 'Berakhir'} ${t.day} ${_bulan[t.month - 1]} '
          '${t.year}, $jam:$menit';
    }
    final tombol = aktif
        ? 'Tambah'
        : habis
        ? 'Aktifkan'
        : 'Beli';
    return Material(
      color: _pil,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              // Cahaya warna lencana VIP, sama seperti banner Beranda.
              CahayaSoft(
                warna: K.action,
                intensitas: .8,
                sebaran: 12,
                child: const LencanaVip(besar: true),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      judul,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      keterangan,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: K.muted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  tombol,
                  style: const TextStyle(
                    color: Color(0xFF16151D),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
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

/// Ajakan atur @username. Tanpa username akun belum bisa di-tag (@mention)
/// atau dicari lewat @; kartu tetap tampil sampai username diatur (popup
/// wajib saat masuk sudah dihapus, jadi di sinilah tempatnya).
class _KartuKlaim extends StatelessWidget {
  const _KartuKlaim({required this.user, required this.onAtur});
  final UserProfile user;
  final VoidCallback onAtur;

  @override
  Widget build(BuildContext context) {
    final aksen = K.accent;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: aksen.withValues(alpha: .45)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              aksen.withValues(alpha: .20),
              aksen.withValues(alpha: .06),
            ],
          ),
        ),
        child: InkWell(
          onTap: onAtur,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
            child: Row(
              children: [
                // Cahaya aksen samar di ikon @username.
                CahayaSoft(
                  warna: aksen,
                  intensitas: .8,
                  sebaran: 10,
                  child: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: aksen.withValues(alpha: .22),
                    ),
                    child: Icon(
                      Icons.alternate_email_rounded,
                      color: aksen,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Atur @username',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: K.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Kamu belum bisa di-tag sampai @username diatur. '
                        'Saran: @${saranHandle(user.name)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: K.muted,
                          fontSize: 11.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: aksen,
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Text(
                    'Atur',
                    style: TextStyle(
                      color: aksen.computeLuminance() > .55
                          ? const Color(0xFF16151D)
                          : Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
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
}

/// Bagian berjudul berisi ubin dua kolom.
class KisiMenu extends StatelessWidget {
  const KisiMenu({super.key, required this.judul, required this.ubin});
  final String judul;
  final List<Widget> ubin;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          judul,
          style: const TextStyle(
            color: K.muted,
            fontSize: 11.5,
            letterSpacing: 1.6,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      for (var i = 0; i < ubin.length; i += 2)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: ubin[i]),
                const SizedBox(width: 10),
                Expanded(
                  child: i + 1 < ubin.length ? ubin[i + 1] : const SizedBox(),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

/// Bagian SOSIAL.
class MenuSosial extends StatelessWidget {
  const MenuSosial({super.key});

  @override
  Widget build(BuildContext context) => KisiMenu(
    judul: 'SOSIAL',
    ubin: [
      UbinMenu(
        ikon: IkonKyora.teman,
        warna: const [Color(0xFF2DD4BF), Color(0xFF0D9488)],
        judul: 'Teman',
        keterangan: 'Daftar teman & permintaan pertemanan',
        onTap: () =>
            openPage(context, const ChatManagerScreen(tampilanAwal: 2)),
      ),
      UbinMenu(
        ikon: IkonKyora.family,
        warna: const [Color(0xFFB794F6), Color(0xFF7C5CFC)],
        judul: 'Clan',
        keterangan: 'Level clan & anggota',
        onTap: () => openPage(context, const ClanScreen()),
      ),
      UbinMenu(
        ikon: IkonKyora.pasangan,
        warna: const [Color(0xFFF472B6), Color(0xFFDB2777)],
        judul: 'Pasangan',
        keterangan: 'Kartu pasangan & afinitas',
        onTap: () => openPage(context, const AfinitasScreen()),
      ),
      UbinMenu(
        ikon: IkonKyora.pesan,
        warna: const [Color(0xFF60A5FA), Color(0xFF2563EB)],
        judul: 'Pesan',
        keterangan: 'Obrolan pribadi & umum',
        onTap: () => openPage(context, const ChatManagerScreen()),
      ),
      UbinMenu(
        ikon: IkonKyora.kyroom,
        warna: const [Color(0xFF4ADE80), Color(0xFF16A34A)],
        judul: 'Kyroom',
        keterangan: 'Ngobrol suara bareng',
        onTap: () => openPage(context, const KyroomScreen()),
      ),
      UbinMenu(
        ikon: IkonKyora.koleksi,
        warna: const [Color(0xFFF9A8D4), Color(0xFFE11D74)],
        judul: 'Koleksi',
        keterangan: 'Bookmark & riwayat',
        onTap: () => openPage(context, const CollectionScreen()),
      ),
    ],
  );
}

class UbinMenu extends StatelessWidget {
  const UbinMenu({
    super.key,
    required this.ikon,
    required this.warna,
    required this.judul,
    required this.keterangan,
    required this.onTap,
  });
  final IkonKyora ikon;
  final List<Color> warna;
  final String judul, keterangan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: _permukaan,
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cahaya mengikuti warna ubin, menggantikan bayangan blur.
            CahayaSoft(
              warna: warna.last,
              intensitas: .9,
              sebaran: 12,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: warna,
                  ),
                ),
                child: Center(
                  child: GambarIkonKyora(
                    ikon,
                    size: 27,
                    isi: Colors.white.withValues(alpha: .32),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              judul,
              style: const TextStyle(
                color: K.text,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              keterangan,
              style: const TextStyle(color: K.muted, fontSize: 11.5),
            ),
          ],
        ),
      ),
    ),
  );
}
