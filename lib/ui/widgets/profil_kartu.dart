import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../screens/afinitas_screen.dart';
import '../screens/chat_manager_screen.dart';
import '../screens/clan_screen.dart';
import '../screens/home_screen.dart' show LencanaPremium;
import '../screens/kyroom_screen.dart';
import '../screens/profile_screen.dart' show CollectionScreen;
import '../theme.dart';
import 'avatar_frame.dart';
import 'common.dart';
import 'ikon_kyora.dart';
import 'level.dart';
import 'profile_backdrop.dart';
import 'tag_user.dart';
import 'verified_badge.dart';
import 'warna_nama.dart';

const Color _permukaan = Color(0x0DFFFFFF);
const Color _pil = Color(0x14FFFFFF);

/// Tombol di atas sampul dibuat lebih gelap supaya tetap terbaca.
const Color _pilSampul = Color(0x66000000);
const Color _ungu = Color(0xFF6C63FF);

/// Huruf rank per tier level: Stone = F, Bronze = E, dan seterusnya.
const List<String> _hurufRank = [
  'F', 'E', 'D', 'C', 'B', 'A', 'S', 'SS', 'SSS', 'EX', //
];

/// "gxyenndev@gmail.com" menjadi "g******ev@gmail.com".
String samarkanEmail(String email) {
  final at = email.indexOf('@');
  if (at < 1) return email;
  final nama = email.substring(0, at);
  final ekor = nama.length > 3 ? nama.substring(nama.length - 2) : '';
  return '${nama[0]}******$ekor${email.substring(at)}';
}

/// Saran @username dari nama: hanya a-z dan angka, 3 sampai 20 karakter.
String saranHandle(String nama) {
  var s = nama.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  if (s.length < 3) s = 'nakama$s';
  return s.length > 20 ? s.substring(0, 20) : s;
}

/// Kartu identitas: tombol atas, avatar + rank, nama, email, Premium, dan
/// ajakan klaim @username.
class KartuIdentitas extends StatefulWidget {
  const KartuIdentitas({
    super.key,
    required this.user,
    required this.xp,
    required this.onLihat,
    required this.onEdit,
    required this.onPengaturan,
    required this.onPremium,
    required this.onAturHandle,
  });

  final UserProfile user;
  final int? xp;
  final VoidCallback onLihat, onEdit, onPengaturan, onPremium, onAturHandle;

  @override
  State<KartuIdentitas> createState() => _KartuIdentitasState();
}

class _KartuIdentitasState extends State<KartuIdentitas> {
  bool _tampilEmail = false;

  String get _kunciTutup => 'klaim_handle_ditutup_${widget.user.id}';

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final app = context.read<AppState>();
    final xp = user.isDeveloper ? xpEternal : widget.xp;
    final warnaLencana = warnaCentang(
      developer: user.isDeveloper,
      admin: user.isAdmin,
      premium: user.isPremium,
      tag: user.tag,
      devTagStyle: user.devTagStyle,
      adminTagStyle: user.adminTagStyle,
    );
    final klaim = !(app.preferences.getBool(_kunciTutup) ?? false);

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
              _TombolPil(ikon: IkonKyora.pensil, label: 'Edit', onTap: widget.onEdit),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'Pengaturan',
                onPressed: widget.onPengaturan,
                style: IconButton.styleFrom(backgroundColor: _pilSampul),
                icon: const GambarIkonKyora(IkonKyora.gerigi, size: 22),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Center(
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: FramedAvatar(
                    url: user.avatar,
                    size: 120,
                    frameId: user.avatarFrame,
                    badgeColor: warnaLencana,
                    userId: user.id,
                  ),
                ),
                if (xp != null) _LencanaRank(xp: xp),
              ],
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
          if (user.email.isNotEmpty)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    _tampilEmail ? user.email : samarkanEmail(user.email),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: K.muted, fontSize: 13),
                  ),
                ),
                IconButton(
                  tooltip: _tampilEmail
                      ? 'Sembunyikan email'
                      : 'Tampilkan email',
                  onPressed: () => setState(() => _tampilEmail = !_tampilEmail),
                  icon: Icon(
                    _tampilEmail ? Icons.visibility_off : Icons.visibility,
                    color: K.muted,
                    size: 18,
                  ),
                ),
              ],
            ),
          const Divider(height: 24, thickness: 1, color: K.hairline),
          _KartuPremium(user: user, onTap: widget.onPremium),
          if (klaim) ...[
            const SizedBox(height: 12),
            _KartuKlaim(
              user: user,
              onAtur: widget.onAturHandle,
              onTutup: () async {
                await app.preferences.setBool(_kunciTutup, true);
                if (mounted) setState(() {});
              },
            ),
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
            height: 190,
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

class _LencanaRank extends StatelessWidget {
  const _LencanaRank({required this.xp});
  final int xp;

  @override
  Widget build(BuildContext context) {
    final idx = indeksTier(levelDariXp(xp));
    final tier = daftarTier[idx];
    return Semantics(
      button: true,
      label: 'Rank ${_hurufRank[idx]}',
      child: GestureDetector(
        onTap: () => tampilkanPopupLevel(context, xp),
        child: Container(
          constraints: const BoxConstraints(minWidth: 62),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [tier.warna, const Color(0xFF3F4556)],
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _hurufRank[idx],
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Text(
                'RANK',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 7,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
        ? 'Premium aktif'
        : habis
        ? 'Premium sudah habis'
        : 'Kyora Premium';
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
              const LencanaPremium(),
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

class _KartuKlaim extends StatelessWidget {
  const _KartuKlaim({
    required this.user,
    required this.onAtur,
    required this.onTutup,
  });
  final UserProfile user;
  final VoidCallback onAtur, onTutup;

  @override
  Widget build(BuildContext context) {
    final punya = user.handle.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0xFF22D3EE), Color(0xFF8B7CFF), Color(0xFFEC4899)],
        ),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 6, 10),
        decoration: BoxDecoration(
          color: const Color(0xFF1F1B30),
          borderRadius: BorderRadius.circular(22.5),
        ),
        child: Row(
          children: [
            Stack(
              children: [
                FramedAvatar(url: user.avatar, size: 48, userId: user.id),
                const Positioned(
                  right: 0,
                  bottom: 0,
                  child: CircleAvatar(
                    radius: 9,
                    backgroundColor: Color(0xFFB565D8),
                    child: Icon(
                      Icons.alternate_email,
                      size: 12,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    punya ? '@username kamu' : 'Klaim @username',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _pil,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '@${punya ? user.handle : saranHandle(user.name)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Biar teman bisa nemuin kamu',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: K.muted, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: onTutup,
                  icon: const Icon(Icons.close, color: K.muted, size: 18),
                ),
                FilledButton(
                  onPressed: onAtur,
                  style: FilledButton.styleFrom(
                    backgroundColor: _ungu,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: const Size(0, 36),
                  ),
                  child: const Text('Atur →'),
                ),
              ],
            ),
          ],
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
        judul: 'Family',
        keterangan: 'Marga, level family & anggota',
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
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: warna,
                ),
                boxShadow: [
                  BoxShadow(
                    color: warna.last.withValues(alpha: .35),
                    blurRadius: 14,
                  ),
                ],
              ),
              child: Center(
                child: GambarIkonKyora(
                  ikon,
                  size: 27,
                  isi: Colors.white.withValues(alpha: .32),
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
