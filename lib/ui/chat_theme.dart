import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'kyora_icons.dart';
import 'theme.dart';
import 'widgets/kyora_komponen.dart';

/// 26 efek animasi latar chat — port 1:1 dari `BubbleTheme.kt` & `ThemeEffects.kt` Kotlin.
enum EfekChat {
  halus,
  bintang,
  aurora,
  sakura,
  komet,
  matrix,
  kilau,
  konfeti,
  kembangApi,
  salju,
  kristal,
  roket,
  plasma,
  pusaran,
  pelangi,
  gelembung,
  not,
  lampu,
  hati,
  petir,
  bara,
  glitch,
  rune,
  kilap,
  tinta,
  campur,
}

class TemaChat {
  const TemaChat({
    required this.id,
    required this.nama,
    required this.deskripsi,
    required this.kategori,
    required this.efek,
    required this.dari,
    required this.ke,
    required this.teks,
    required this.aksen,
  });

  final String id, nama, deskripsi, kategori;
  final EfekChat efek;
  final Color dari, ke, teks, aksen;

  bool get beranimasi => efek != EfekChat.halus;
  bool get bawaan => id == idTemaBawaan;

  @override
  bool operator ==(Object other) => other is TemaChat && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Id tema bawaan; satu-satunya tema untuk akun tanpa akses Premium.
const String idTemaBawaan = 'kyora';

/// Kategori tema, urut persis `KATEGORI_TEMA` Kotlin.
const List<String> kategoriTema = [
  'Alam',
  'Neon',
  'Perayaan',
  'Gaya',
  'Aksesori',
  'Ramai',
];

/// Katalog 39 tema chat — warna persis `KATALOG_TEMA` BubbleTheme.kt.
/// Bukan const: tema bawaan mengikuti aksen aktif (KyoraChatFrom/To/Accent),
/// sama seperti katalog Kotlin yang dibangun ulang tiap dibaca.
List<TemaChat> get katalogTemaChat => [
  TemaChat(
    id: 'kyora',
    nama: 'Kyora',
    deskripsi:
        'Tema bawaan — mengikuti warna aksen pilihanmu, tanpa animasi ramai.',
    kategori: 'Gaya',
    efek: EfekChat.halus,
    dari: K.chatFrom,
    ke: K.chatTo,
    teks: Colors.white,
    aksen: K.accent,
  ),
  TemaChat(
    id: 'aurora',
    nama: 'Aurora Dream',
    deskripsi: 'Cahaya aurora bergeser lembut di langit malam.',
    kategori: 'Alam',
    efek: EfekChat.aurora,
    dari: Color(0xFF6D5BD0),
    ke: Color(0xFF3FBFA8),
    teks: Colors.white,
    aksen: Color(0xFF7BF1D0),
  ),
  TemaChat(
    id: 'galaxy',
    nama: 'Galaxy',
    deskripsi: 'Peta bintang berpendar dengan bokeh jauh.',
    kategori: 'Alam',
    efek: EfekChat.bintang,
    dari: Color(0xFF5B4BC4),
    ke: Color(0xFF8B5CF6),
    teks: Colors.white,
    aksen: Color(0xFFC4B5FD),
  ),
  TemaChat(
    id: 'sakura',
    nama: 'Sakura Storm',
    deskripsi: 'Kelopak sakura beterbangan lembut.',
    kategori: 'Alam',
    efek: EfekChat.sakura,
    dari: Color(0xFFD8699E),
    ke: Color(0xFFF0A8C6),
    teks: Colors.white,
    aksen: Color(0xFFFFC2DA),
  ),
  TemaChat(
    id: 'snow',
    nama: 'Snow Blizzard',
    deskripsi: 'Salju turun tertiup angin.',
    kategori: 'Alam',
    efek: EfekChat.salju,
    dari: Color(0xFF4A6FA5),
    ke: Color(0xFF9CC4E8),
    teks: Colors.white,
    aksen: Color(0xFFE8F4FF),
  ),
  TemaChat(
    id: 'crystal',
    nama: 'Crystal',
    deskripsi: 'Kristal es tumbuh, salju turun perlahan.',
    kategori: 'Alam',
    efek: EfekChat.kristal,
    dari: Color(0xFF3E8FB8),
    ke: Color(0xFF8FD8E8),
    teks: Colors.white,
    aksen: Color(0xFFD6F6FF),
  ),
  TemaChat(
    id: 'ocean',
    nama: 'Ocean Bubbles',
    deskripsi: 'Gelombang biru dan gelembung naik.',
    kategori: 'Alam',
    efek: EfekChat.gelembung,
    dari: Color(0xFF2A6FA8),
    ke: Color(0xFF4FB3D9),
    teks: Colors.white,
    aksen: Color(0xFFAEE8FA),
  ),
  TemaChat(
    id: 'petir',
    nama: 'Lightning Storm',
    deskripsi: 'Badai petir dengan kilatan sesaat.',
    kategori: 'Alam',
    efek: EfekChat.petir,
    dari: Color(0xFF3B4A8C),
    ke: Color(0xFF7C86E8),
    teks: Colors.white,
    aksen: Color(0xFFE8EAFF),
  ),
  TemaChat(
    id: 'inferno',
    nama: 'Inferno',
    deskripsi: 'Api nyata dan bara yang naik.',
    kategori: 'Alam',
    efek: EfekChat.bara,
    dari: Color(0xFFB03A1A),
    ke: Color(0xFFF07316),
    teks: Colors.white,
    aksen: Color(0xFFFFC24B),
  ),
  TemaChat(
    id: 'volcano',
    nama: 'Volcano',
    deskripsi: 'Api, petir, dan meteor sekaligus — paling ramai.',
    kategori: 'Ramai',
    efek: EfekChat.campur,
    dari: Color(0xFF8C1F14),
    ke: Color(0xFFE04A1E),
    teks: Colors.white,
    aksen: Color(0xFFFFB13B),
  ),
  TemaChat(
    id: 'cyberpunk',
    nama: 'Cyberpunk',
    deskripsi: 'Laser, glitch, dan aliran data neon.',
    kategori: 'Neon',
    efek: EfekChat.glitch,
    dari: Color(0xFF6A1FB0),
    ke: Color(0xFF00D4FF),
    teks: Colors.white,
    aksen: Color(0xFF00F5D4),
  ),
  TemaChat(
    id: 'neon',
    nama: 'Neon Cyber',
    deskripsi: 'Cincin neon berdenyut dengan kilau.',
    kategori: 'Neon',
    efek: EfekChat.rune,
    dari: Color(0xFF5B2BE0),
    ke: Color(0xFFB14BFF),
    teks: Colors.white,
    aksen: Color(0xFF00E5FF),
  ),
  TemaChat(
    id: 'matrix',
    nama: 'Matrix Rain',
    deskripsi: 'Garis pindai dan hujan karakter digital.',
    kategori: 'Neon',
    efek: EfekChat.matrix,
    dari: Color(0xFF1F6B3A),
    ke: Color(0xFF3DDC84),
    teks: Colors.white,
    aksen: Color(0xFF7CFF9E),
  ),
  TemaChat(
    id: 'plasma',
    nama: 'Plasma Storm',
    deskripsi: 'Inti plasma dengan busur dan cincin.',
    kategori: 'Neon',
    efek: EfekChat.plasma,
    dari: Color(0xFF5A2BC4),
    ke: Color(0xFFB44BFF),
    teks: Colors.white,
    aksen: Color(0xFF7BF1FF),
  ),
  TemaChat(
    id: 'vortex',
    nama: 'Vortex',
    deskripsi: 'Partikel spiral terhisap menuju pusat.',
    kategori: 'Neon',
    efek: EfekChat.pusaran,
    dari: Color(0xFF4A2A9E),
    ke: Color(0xFF9B6BFF),
    teks: Colors.white,
    aksen: Color(0xFFD3BBFF),
  ),
  TemaChat(
    id: 'reactor',
    nama: 'Energy Reactor',
    deskripsi: 'Cincin energi berputar dan berdenyut.',
    kategori: 'Neon',
    efek: EfekChat.rune,
    dari: Color(0xFF1F7A8C),
    ke: Color(0xFF3DD9C0),
    teks: Colors.white,
    aksen: Color(0xFF9BFFF0),
  ),
  TemaChat(
    id: 'fireworks',
    nama: 'Fireworks',
    deskripsi: 'Ledakan kembang api dan percikan.',
    kategori: 'Perayaan',
    efek: EfekChat.kembangApi,
    dari: Color(0xFF7A2BC4),
    ke: Color(0xFFE04BB0),
    teks: Colors.white,
    aksen: Color(0xFFFFD166),
  ),
  TemaChat(
    id: 'confetti',
    nama: 'Confetti Cannon',
    deskripsi: 'Hujan konfeti warna-warni.',
    kategori: 'Perayaan',
    efek: EfekChat.konfeti,
    dari: Color(0xFFB03AA0),
    ke: Color(0xFFE86BB0),
    teks: Colors.white,
    aksen: Color(0xFFFFE066),
  ),
  TemaChat(
    id: 'natal',
    nama: 'Christmas',
    deskripsi: 'Salju, lampu kelap-kelip, dan bintang.',
    kategori: 'Perayaan',
    efek: EfekChat.lampu,
    dari: Color(0xFF1F6B4A),
    ke: Color(0xFF3FBF7F),
    teks: Colors.white,
    aksen: Color(0xFFFF5A5A),
  ),
  TemaChat(
    id: 'eid',
    nama: 'Eid Mubarak',
    deskripsi: 'Bulan sabit, lentera, dan bintang.',
    kategori: 'Perayaan',
    efek: EfekChat.bintang,
    dari: Color(0xFF1F7A6B),
    ke: Color(0xFF46C4A0),
    teks: Colors.white,
    aksen: Color(0xFFFFE08A),
  ),
  TemaChat(
    id: 'merdeka',
    nama: 'Merdeka 17 Agustus',
    deskripsi: 'Merah putih dengan kilau perayaan.',
    kategori: 'Perayaan',
    efek: EfekChat.kilau,
    dari: Color(0xFFB01B1B),
    ke: Color(0xFFE04A4A),
    teks: Colors.white,
    aksen: Color(0xFFFFF5F5),
  ),
  TemaChat(
    id: 'lofi',
    nama: 'Lofi',
    deskripsi: 'Not musik melayang santai.',
    kategori: 'Gaya',
    efek: EfekChat.not,
    dari: Color(0xFF6B5B8C),
    ke: Color(0xFFA88BC4),
    teks: Colors.white,
    aksen: Color(0xFFE0C8FF),
  ),
  TemaChat(
    id: 'macaron',
    nama: 'Macaron',
    deskripsi: 'Warna pastel lembut, tanpa keramaian.',
    kategori: 'Gaya',
    efek: EfekChat.kilau,
    dari: Color(0xFFB48BC4),
    ke: Color(0xFFF0B8D8),
    teks: Colors.white,
    aksen: Color(0xFFFFE0F0),
  ),
  TemaChat(
    id: 'chrome',
    nama: 'Chrome',
    deskripsi: 'Kilau logam berputar.',
    kategori: 'Gaya',
    efek: EfekChat.kilap,
    dari: Color(0xFF5A5F7A),
    ke: Color(0xFF9BA3C4),
    teks: Colors.white,
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'comic',
    nama: 'Comic Book',
    deskripsi: 'Warna tebal bergaya komik.',
    kategori: 'Gaya',
    efek: EfekChat.konfeti,
    dari: Color(0xFF3B5BC4),
    ke: Color(0xFF6B8BFF),
    teks: Colors.white,
    aksen: Color(0xFFFFD93B),
  ),
  TemaChat(
    id: 'notebook',
    nama: 'Notebook',
    deskripsi: 'Kertas catatan dengan garis tipis.',
    kategori: 'Gaya',
    efek: EfekChat.halus,
    dari: Color(0xFF6B6250),
    ke: Color(0xFF9C8F76),
    teks: Color(0xFF1A1610),
    aksen: Color(0xFFE8DCC0),
  ),
  TemaChat(
    id: 'polaroid',
    nama: 'Polaroid',
    deskripsi: 'Bingkai foto jadul dengan kilau.',
    kategori: 'Gaya',
    efek: EfekChat.kilap,
    dari: Color(0xFF6B6355),
    ke: Color(0xFFA89880),
    teks: Colors.white,
    aksen: Color(0xFFF5EDE0),
  ),
  TemaChat(
    id: 'brutalist',
    nama: 'Brutalist',
    deskripsi: 'Bentuk tegas, warna berani.',
    kategori: 'Gaya',
    efek: EfekChat.glitch,
    dari: Color(0xFFB01B1B),
    ke: Color(0xFFE85A1B),
    teks: Colors.white,
    aksen: Color(0xFFFFE03B),
  ),
  TemaChat(
    id: 'tinta',
    nama: 'Ink Brush',
    deskripsi: 'Sapuan kuas tinta dan stempel merah.',
    kategori: 'Gaya',
    efek: EfekChat.tinta,
    dari: Color(0xFF3A3A3A),
    ke: Color(0xFF6B6B6B),
    teks: Colors.white,
    aksen: Color(0xFFD93030),
  ),
  TemaChat(
    id: 'pelangi',
    nama: 'Rainbow Wave',
    deskripsi: 'Pita pelangi mengalir.',
    kategori: 'Gaya',
    efek: EfekChat.pelangi,
    dari: Color(0xFF7A5BC4),
    ke: Color(0xFFE86BA8),
    teks: Colors.white,
    aksen: Color(0xFFFFD166),
  ),
  TemaChat(
    id: 'heart',
    nama: 'Heart Pulse',
    deskripsi: 'Hati berdenyut lembut.',
    kategori: 'Aksesori',
    efek: EfekChat.hati,
    dari: Color(0xFFB03A6B),
    ke: Color(0xFFE86B9E),
    teks: Colors.white,
    aksen: Color(0xFFFFB8D4),
  ),
  TemaChat(
    id: 'magical',
    nama: 'Magical Girl',
    deskripsi: 'Rune mengorbit dengan sinar surgawi.',
    kategori: 'Aksesori',
    efek: EfekChat.rune,
    dari: Color(0xFF8B4BC4),
    ke: Color(0xFFE0A8FF),
    teks: Colors.white,
    aksen: Color(0xFFFFE8A8),
  ),
  TemaChat(
    id: 'disco',
    nama: 'Disco Glitter',
    deskripsi: 'Kilau berputar seperti bola disko.',
    kategori: 'Aksesori',
    efek: EfekChat.kilap,
    dari: Color(0xFF5A2BA8),
    ke: Color(0xFFB44BE8),
    teks: Colors.white,
    aksen: Color(0xFFFFE066),
  ),
  TemaChat(
    id: 'sparkle',
    nama: 'Sparkle Storm',
    deskripsi: 'Badai kilau kecil di seluruh layar.',
    kategori: 'Aksesori',
    efek: EfekChat.kilau,
    dari: Color(0xFF6B4BC4),
    ke: Color(0xFFB49CFF),
    teks: Colors.white,
    aksen: Color(0xFFFFF5B8),
  ),
  TemaChat(
    id: 'fairy',
    nama: 'Fairy Lights',
    deskripsi: 'Lampu kecil berkedip di sepanjang tali.',
    kategori: 'Aksesori',
    efek: EfekChat.lampu,
    dari: Color(0xFF7A5BA8),
    ke: Color(0xFFC49BE8),
    teks: Colors.white,
    aksen: Color(0xFFFFE8A8),
  ),
  TemaChat(
    id: 'komet',
    nama: 'Comet Storm',
    deskripsi: 'Komet melintas cepat di antara bintang.',
    kategori: 'Ramai',
    efek: EfekChat.komet,
    dari: Color(0xFF4B5BC4),
    ke: Color(0xFF8B9CFF),
    teks: Colors.white,
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'rokets',
    nama: 'Rocket Launch',
    deskripsi: 'Roket meluncur dengan jejak dan asap.',
    kategori: 'Ramai',
    efek: EfekChat.roket,
    dari: Color(0xFF8C5A1F),
    ke: Color(0xFFE0A03B),
    teks: Colors.white,
    aksen: Color(0xFFFFE9B8),
  ),
  TemaChat(
    id: 'ledakan',
    nama: 'Star Burst',
    deskripsi: 'Ledakan bintang dengan gelombang dan pecahan.',
    kategori: 'Ramai',
    efek: EfekChat.kembangApi,
    dari: Color(0xFF6A2BC4),
    ke: Color(0xFFC44BFF),
    teks: Colors.white,
    aksen: Color(0xFFFFF0A8),
  ),
  TemaChat(
    id: 'campur',
    nama: 'Semua Efek',
    deskripsi: 'Semua efek sekaligus — paling ramai.',
    kategori: 'Ramai',
    efek: EfekChat.campur,
    dari: Color(0xFF6D28D9),
    ke: Color(0xFFC44BFF),
    teks: Colors.white,
    aksen: Color(0xFF7BF1FF),
  ),
];

/// Tema dikelompokkan per kategori, urut [kategoriTema] (`temaPerKategori`).
List<(String, List<TemaChat>)> temaPerKategori() => [
  for (final kategori in kategoriTema)
    if (katalogTemaChat.where((t) => t.kategori == kategori).isNotEmpty)
      (kategori, katalogTemaChat.where((t) => t.kategori == kategori).toList()),
];

/// Cari tema per id (trim + huruf kecil seperti `temaChat()` Kotlin);
/// kosong/tak dikenal kembali ke bawaan.
TemaChat temaChatById(String? id) {
  final kunci = (id ?? '').trim().toLowerCase();
  if (kunci.isEmpty) return katalogTemaChat.first;
  return katalogTemaChat.firstWhere(
    (t) => t.id == kunci,
    orElse: () => katalogTemaChat.first,
  );
}

/// Gerbang Premium tema chat (`ThemeStore.kt`): tema selain bawaan hanya
/// untuk Premium/admin/Developer/owner (`AppState.premiumAccess`).
bool bolehPakaiTemaChat({
  required bool premiumAccess,
  required String temaId,
}) => premiumAccess || temaId == idTemaBawaan;

/// Penyimpanan tema chat aktif — port `ThemeStore.kt` Kotlin.
///
/// Disimpan **per akun**: kunci `tema_<akunId>` (`tema_tamu` bila belum
/// masuk), pola sama seperti Kotlin, sehingga berganti akun berarti
/// berganti tema. Kunci global lama Flutter (`kyora_chat_tema`) dimigrasi
/// sekali ke kunci akun saat akun dikenal, lalu dihapus.
///
/// Fitur Premium: akun tanpa hak selalu memakai tema bawaan, dan tema yang
/// pernah tersimpan **dihapus** (bukan sekadar diabaikan) supaya tidak
/// muncul lagi saat masa Premium habis. Pengecualian Kotlin: saat akun
/// belum dikenal (aplikasi baru dibuka) jangan hapus apa pun, supaya tema
/// milik akun Premium tidak hilang sebelum login — [akunId] null.
class ChatThemeStore extends ValueNotifier<TemaChat> {
  ChatThemeStore() : super(katalogTemaChat.first);

  static final ChatThemeStore instance = ChatThemeStore();

  /// Kunci global lama (sebelum per-akun); hanya untuk migrasi.
  static const _kunciLama = 'kyora_chat_tema';
  static const _awalanKunci = 'tema_';

  static String _kunci(String? akunId) => '$_awalanKunci${akunId ?? 'tamu'}';

  Future<void> load({
    SharedPreferences? prefs,
    bool premiumAccess = false,
    String? akunId,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (!premiumAccess) {
      if (akunId != null) {
        await p.remove(_kunci(akunId));
        await p.remove(_kunciLama);
      }
      value = katalogTemaChat.first;
      return;
    }
    // Migrasi kunci global lama ke kunci akun ini (sekali, saat dikenal).
    final lama = p.getString(_kunciLama);
    if (akunId != null && lama != null) {
      if (p.getString(_kunci(akunId)) == null) {
        await p.setString(_kunci(akunId), lama);
      }
      await p.remove(_kunciLama);
    }
    value = temaChatById(p.getString(_kunci(akunId)) ?? lama);
  }

  /// Simpan pilihan; true bila tema yang diminta benar-benar terpasang.
  /// Non-Premium: semua tema tersimpan dihapus + kembali bawaan
  /// (Kotlin `simpan` memanggil `hapusTersimpan` tanpa akun).
  Future<bool> select(
    TemaChat tema, {
    SharedPreferences? prefs,
    bool premiumAccess = false,
    String? akunId,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (!premiumAccess) {
      await hapusTersimpan(prefs: p);
      return tema.bawaan;
    }
    value = tema;
    await p.setString(_kunci(akunId), tema.id);
    await p.remove(_kunciLama);
    return true;
  }

  /// Hapus tema tersimpan + kembali bawaan (`hapusTersimpan` Kotlin):
  /// [akunId] terisi = kunci akun itu saja; null = semua kunci `tema_*`
  /// (dan kunci global lama).
  Future<void> hapusTersimpan({
    SharedPreferences? prefs,
    String? akunId,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (akunId != null) {
      await p.remove(_kunci(akunId));
    } else {
      for (final kunci in p.getKeys().where(
        (k) => k.startsWith(_awalanKunci) || k == _kunciLama,
      )) {
        await p.remove(kunci);
      }
    }
    value = katalogTemaChat.first;
  }
}

/// Renderer animasi Canvas untuk seluruh 26 [EfekChat] tanpa aset gambar eksternal.
/// Gradasi dasar latar tema (`gambarLatarTema` ThemeEffects.kt):
/// dari 7% di atas hitam → hitam pekat → ke 4% di atas hitam, vertikal.
LinearGradient gradasiLatarTema(TemaChat tema) => LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [
    Color.alphaBlend(tema.dari.withValues(alpha: 0.07), Colors.black),
    Colors.black,
    Color.alphaBlend(tema.ke.withValues(alpha: 0.04), Colors.black),
  ],
);

class ChatThemeBackdrop extends StatefulWidget {
  const ChatThemeBackdrop({super.key, required this.tema});
  final TemaChat tema;

  @override
  State<ChatThemeBackdrop> createState() => _ChatThemeBackdropState();
}

class _ChatThemeBackdropState extends State<ChatThemeBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tema.efek == EfekChat.halus ||
        MediaQuery.disableAnimationsOf(context)) {
      return DecoratedBox(
        decoration: BoxDecoration(gradient: gradasiLatarTema(widget.tema)),
      );
    }
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) => CustomPaint(
        painter: _ChatEffectPainter(widget.tema, _ctrl.value),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _ChatEffectPainter extends CustomPainter {
  _ChatEffectPainter(this.tema, this.t);
  final TemaChat tema;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final accent = tema.aksen;
    final bgPaint = Paint()
      ..shader = gradasiLatarTema(tema).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final count = tema.efek == EfekChat.campur ? 34 : 22;
    for (var i = 0; i < count; i++) {
      final seed = (i * 1.6180339) % 1.0;
      final phase = (t + seed) % 1.0;
      final x = ((seed * 3.7 + i * 0.17) % 1.0) * size.width;
      final yFall = phase * size.height;
      final yRise = (1.0 - phase) * size.height;
      final alpha = (math.sin(phase * math.pi) * 0.28).clamp(0.03, 0.30);
      final p = Paint()..color = accent.withValues(alpha: alpha);

      switch (tema.efek) {
        case EfekChat.aurora:
        case EfekChat.pelangi:
        case EfekChat.plasma:
          final r = size.width * (0.25 + 0.15 * seed);
          final cx = size.width * (0.2 + 0.6 * ((seed + t) % 1.0));
          final cy = size.height * (0.15 + 0.7 * seed);
          canvas.drawCircle(
            Offset(cx, cy),
            r,
            Paint()
              ..shader =
                  RadialGradient(
                    colors: [accent.withValues(alpha: .10), Colors.transparent],
                  ).createShader(
                    Rect.fromCircle(center: Offset(cx, cy), radius: r),
                  ),
          );
          break;
        case EfekChat.komet:
        case EfekChat.petir:
        case EfekChat.kilap:
          final sx = ((seed + t * 1.4) % 1.2 - 0.1) * size.width;
          final sy = ((seed * 2.1 + t) % 1.0) * size.height;
          canvas.drawLine(
            Offset(sx, sy),
            Offset(sx - 26, sy - 18),
            p
              ..strokeWidth = 1.6
              ..strokeCap = StrokeCap.round,
          );
          break;
        case EfekChat.gelembung:
        case EfekChat.bara:
        case EfekChat.roket:
        case EfekChat.not:
        case EfekChat.hati:
          canvas.drawCircle(
            Offset(x + math.sin(phase * math.pi * 4) * 10, yRise),
            2.2 + (i % 4),
            p,
          );
          break;
        case EfekChat.matrix:
        case EfekChat.glitch:
          canvas.drawRect(Rect.fromLTWH(x, yFall, 2.2, 10 + (i % 10)), p);
          break;
        case EfekChat.pusaran:
        case EfekChat.rune:
          final angle = phase * math.pi * 2 + i;
          final rad = (0.15 + 0.35 * seed) * size.shortestSide;
          canvas.drawCircle(
            Offset(
              size.width / 2 + math.cos(angle) * rad,
              size.height / 2 + math.sin(angle) * rad,
            ),
            2.5,
            p,
          );
          break;
        default:
          canvas.drawCircle(
            Offset(x + math.cos(phase * math.pi * 3 + i) * 8, yFall),
            1.8 + (i % 3) * 1.1,
            p,
          );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChatEffectPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.tema.id != tema.id;
}

/// Bottom sheet pemilih tema chat. Tema selain bawaan khusus Premium
/// (gerbang `ThemeStore.kt`): non-Premium melihat kunci emas dan ketukan
/// membuka penjelasan, tidak memasang tema.
Future<void> showChatThemeSheet(
  BuildContext context, {
  bool premiumAccess = false,
  String? akunId,
}) async {
  final aktif = ChatThemeStore.instance.value;
  await showKyoraSheet<void>(
    context,
    tinggiMaks: 0.92,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KyoraSheetHeader(
          judul: 'Tema obrolan',
          subjudul: premiumAccess
              ? '${katalogTemaChat.length} tema bubble & ${EfekChat.values.length} efek latar'
              : 'Tema selain Kyora khusus Premium',
          ikon: KyoraIcons.star,
          onClose: () => Navigator.pop(ctx),
        ),
        for (final (kat, daftar) in temaPerKategori()) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
            child: Text(
              kat,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: K.muted,
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in daftar)
                _UbinTema(
                  tema: t,
                  aktif: t.id == aktif.id,
                  terkunci: !bolehPakaiTemaChat(
                    premiumAccess: premiumAccess,
                    temaId: t.id,
                  ),
                  onTap: () async {
                    if (!bolehPakaiTemaChat(
                      premiumAccess: premiumAccess,
                      temaId: t.id,
                    )) {
                      await showKyoraDialog<void>(
                        ctx,
                        judul: 'Khusus Premium',
                        isi:
                            'Tema ${t.nama} hanya untuk Premium, admin, '
                            'dan Developer. Akunmu memakai tema bawaan Kyora.',
                        labelBatal: null,
                      );
                      return;
                    }
                    await ChatThemeStore.instance.select(
                      t,
                      premiumAccess: premiumAccess,
                      akunId: akunId,
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ],
      ],
    ),
  );
}

class _UbinTema extends StatelessWidget {
  const _UbinTema({
    required this.tema,
    required this.aktif,
    required this.terkunci,
    required this.onTap,
  });
  final TemaChat tema;
  final bool aktif;
  final bool terkunci;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => KyoraClickable(
    onTap: onTap,
    borderRadius: BorderRadius.circular(K.radiusBaris),
    child: Container(
      width: 158,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: aktif ? K.pilihanBrush : K.surface,
        borderRadius: BorderRadius.circular(K.radiusBaris),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [tema.dari, tema.ke]),
            ),
            child: aktif
                ? Icon(KyoraIcons.checkCircle, size: 16, color: tema.teks)
                : terkunci
                ? const Icon(KyoraIcons.lock, size: 14, color: K.gold)
                : null,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tema.nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: K.text,
                  ),
                ),
                Text(
                  tema.deskripsi,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.5, color: K.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
