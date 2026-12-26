import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'kyora_icons.dart';
import 'theme.dart';

/// 26 efek animasi latar chat — port 1:1 dari `BubbleTheme.kt` & `ThemeEffects.kt` Kotlin.
enum EfekChat { halus, bintang, aurora, sakura, komet, matrix, kilau, konfeti, kembangApi, salju, kristal, roket, plasma, pusaran, pelangi, gelembung, not, lampu, hati, petir, bara, glitch, rune, kilap, tinta, campur }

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
}

/// Katalog tema bubble chat — disinkronkan persis dengan `KATALOG_TEMA` Kotlin.
const List<TemaChat> katalogTemaChat = [
  TemaChat(
    id: 'kyora',
    nama: 'Kyora',
    deskripsi: 'Tema bawaan — mengikuti warna aksen pilihanmu, tanpa animasi ramai.',
    kategori: 'Gaya',
    efek: EfekChat.halus,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'aurora',
    nama: 'Aurora Dream',
    deskripsi: 'Cahaya aurora bergeser lembut di langit malam.',
    kategori: 'Alam',
    efek: EfekChat.aurora,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'galaxy',
    nama: 'Galaxy',
    deskripsi: 'Peta bintang berpendar dengan bokeh jauh.',
    kategori: 'Alam',
    efek: EfekChat.bintang,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'sakura',
    nama: 'Sakura Storm',
    deskripsi: 'Kelopak sakura beterbangan lembut.',
    kategori: 'Alam',
    efek: EfekChat.sakura,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'snow',
    nama: 'Snow Blizzard',
    deskripsi: 'Salju turun tertiup angin.',
    kategori: 'Alam',
    efek: EfekChat.salju,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'crystal',
    nama: 'Crystal',
    deskripsi: 'Kristal es tumbuh, salju turun perlahan.',
    kategori: 'Alam',
    efek: EfekChat.kristal,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'ocean',
    nama: 'Ocean Bubbles',
    deskripsi: 'Gelombang biru dan gelembung naik.',
    kategori: 'Alam',
    efek: EfekChat.gelembung,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'petir',
    nama: 'Lightning Storm',
    deskripsi: 'Badai petir dengan kilatan sesaat.',
    kategori: 'Alam',
    efek: EfekChat.petir,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'inferno',
    nama: 'Inferno',
    deskripsi: 'Api nyata dan bara yang naik.',
    kategori: 'Alam',
    efek: EfekChat.bara,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'volcano',
    nama: 'Volcano',
    deskripsi: 'Api, petir, dan meteor sekaligus — paling ramai.',
    kategori: 'Ramai',
    efek: EfekChat.campur,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'cyberpunk',
    nama: 'Cyberpunk',
    deskripsi: 'Laser, glitch, dan aliran data neon.',
    kategori: 'Neon',
    efek: EfekChat.glitch,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'neon',
    nama: 'Neon Cyber',
    deskripsi: 'Cincin neon berdenyut dengan kilau.',
    kategori: 'Neon',
    efek: EfekChat.rune,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'matrix',
    nama: 'Matrix Rain',
    deskripsi: 'Garis pindai dan hujan karakter digital.',
    kategori: 'Neon',
    efek: EfekChat.matrix,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'plasma',
    nama: 'Plasma Storm',
    deskripsi: 'Inti plasma dengan busur dan cincin.',
    kategori: 'Neon',
    efek: EfekChat.plasma,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'vortex',
    nama: 'Vortex',
    deskripsi: 'Partikel spiral terhisap menuju pusat.',
    kategori: 'Neon',
    efek: EfekChat.pusaran,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'reactor',
    nama: 'Energy Reactor',
    deskripsi: 'Cincin energi berputar dan berdenyut.',
    kategori: 'Neon',
    efek: EfekChat.rune,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'fireworks',
    nama: 'Fireworks',
    deskripsi: 'Ledakan kembang api dan percikan.',
    kategori: 'Perayaan',
    efek: EfekChat.kembangApi,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'confetti',
    nama: 'Confetti Cannon',
    deskripsi: 'Hujan konfeti warna-warni.',
    kategori: 'Perayaan',
    efek: EfekChat.konfeti,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'natal',
    nama: 'Christmas',
    deskripsi: 'Salju, lampu kelap-kelip, dan bintang.',
    kategori: 'Perayaan',
    efek: EfekChat.lampu,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'eid',
    nama: 'Eid Mubarak',
    deskripsi: 'Bulan sabit, lentera, dan bintang.',
    kategori: 'Perayaan',
    efek: EfekChat.bintang,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'merdeka',
    nama: 'Merdeka 17 Agustus',
    deskripsi: 'Merah putih dengan kilau perayaan.',
    kategori: 'Perayaan',
    efek: EfekChat.kilau,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'lofi',
    nama: 'Lofi',
    deskripsi: 'Not musik melayang santai.',
    kategori: 'Gaya',
    efek: EfekChat.not,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'macaron',
    nama: 'Macaron',
    deskripsi: 'Warna pastel lembut, tanpa keramaian.',
    kategori: 'Gaya',
    efek: EfekChat.kilau,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'chrome',
    nama: 'Chrome',
    deskripsi: 'Kilau logam berputar.',
    kategori: 'Gaya',
    efek: EfekChat.kilap,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'comic',
    nama: 'Comic Book',
    deskripsi: 'Warna tebal bergaya komik.',
    kategori: 'Gaya',
    efek: EfekChat.konfeti,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'notebook',
    nama: 'Notebook',
    deskripsi: 'Kertas catatan dengan garis tipis.',
    kategori: 'Gaya',
    efek: EfekChat.halus,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'polaroid',
    nama: 'Polaroid',
    deskripsi: 'Bingkai foto jadul dengan kilau.',
    kategori: 'Gaya',
    efek: EfekChat.kilap,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'brutalist',
    nama: 'Brutalist',
    deskripsi: 'Bentuk tegas, warna berani.',
    kategori: 'Gaya',
    efek: EfekChat.glitch,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'tinta',
    nama: 'Ink Brush',
    deskripsi: 'Sapuan kuas tinta dan stempel merah.',
    kategori: 'Gaya',
    efek: EfekChat.tinta,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'pelangi',
    nama: 'Rainbow Wave',
    deskripsi: 'Pita pelangi mengalir.',
    kategori: 'Gaya',
    efek: EfekChat.pelangi,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'heart',
    nama: 'Heart Pulse',
    deskripsi: 'Hati berdenyut lembut.',
    kategori: 'Aksesori',
    efek: EfekChat.hati,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'magical',
    nama: 'Magical Girl',
    deskripsi: 'Rune mengorbit dengan sinar surgawi.',
    kategori: 'Aksesori',
    efek: EfekChat.rune,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'disco',
    nama: 'Disco Glitter',
    deskripsi: 'Kilau berputar seperti bola disko.',
    kategori: 'Aksesori',
    efek: EfekChat.kilap,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'sparkle',
    nama: 'Sparkle Storm',
    deskripsi: 'Badai kilau kecil di seluruh layar.',
    kategori: 'Aksesori',
    efek: EfekChat.kilau,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'fairy',
    nama: 'Fairy Lights',
    deskripsi: 'Lampu kecil berkedip di sepanjang tali.',
    kategori: 'Aksesori',
    efek: EfekChat.lampu,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'komet',
    nama: 'Comet Storm',
    deskripsi: 'Komet melintas cepat di antara bintang.',
    kategori: 'Ramai',
    efek: EfekChat.komet,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'rokets',
    nama: 'Rocket Launch',
    deskripsi: 'Roket meluncur dengan jejak dan asap.',
    kategori: 'Ramai',
    efek: EfekChat.roket,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'ledakan',
    nama: 'Star Burst',
    deskripsi: 'Ledakan bintang dengan gelombang dan pecahan.',
    kategori: 'Ramai',
    efek: EfekChat.kembangApi,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
  TemaChat(
    id: 'campur',
    nama: 'Semua Efek',
    deskripsi: 'Semua efek sekaligus — paling ramai.',
    kategori: 'Ramai',
    efek: EfekChat.campur,
    dari: Color(0xFFFFFFFF),
    ke: Color(0xFFFFFFFF),
    teks: Color(0xFFFFFFFF),
    aksen: Color(0xFFFFFFFF),
  ),
];

TemaChat temaChatById(String? id) => katalogTemaChat.firstWhere(
  (t) => t.id == id,
  orElse: () => katalogTemaChat.first,
);

/// Penyimpanan tema chat aktif — port `ThemeStore.kt` Kotlin.
class ChatThemeStore extends ValueNotifier<TemaChat> {
  ChatThemeStore() : super(katalogTemaChat.first);

  static final ChatThemeStore instance = ChatThemeStore();
  static const _prefKey = 'kyora_chat_tema';

  Future<void> load([SharedPreferences? prefs]) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    // Tanpa nilai tersimpan (mis. setelah logout wipe) kembali ke bawaan.
    value = temaChatById(p.getString(_prefKey));
  }

  Future<void> select(TemaChat tema, [SharedPreferences? prefs]) async {
    if (value.id == tema.id) return;
    value = tema;
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.setString(_prefKey, tema.id);
  }
}

/// Renderer animasi Canvas untuk seluruh 26 [EfekChat] tanpa aset gambar eksternal.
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
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              widget.tema.aksen.withValues(alpha: .08),
              Colors.transparent,
              widget.tema.dari.withValues(alpha: .06),
            ],
          ),
        ),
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
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          accent.withValues(alpha: .09),
          Colors.transparent,
          tema.dari.withValues(alpha: .07),
        ],
      ).createShader(Offset.zero & size);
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
              ..shader = RadialGradient(
                colors: [accent.withValues(alpha: .10), Colors.transparent],
              ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r)),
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
            p..strokeWidth = 1.6..strokeCap = StrokeCap.round,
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

/// Bottom sheet pemilih tema bubble chat — mengikuti aturan `DESIGN.md` (#141319).
Future<void> showChatThemeSheet(BuildContext context) async {
  final aktif = ChatThemeStore.instance.value;
  final kategoriList = katalogTemaChat.map((e) => e.kategori).toSet().toList();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: K.sheetSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .72,
      maxChildSize: .92,
      minChildSize: .45,
      builder: (_, scroll) => SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Tema obrolan',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: K.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${katalogTemaChat.length} tema bubble & ${EfekChat.values.length} efek latar Canvas',
                          style: const TextStyle(fontSize: 12, color: K.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(KyoraIcons.close, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  for (final kat in kategoriList) ...[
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
                        for (final t in katalogTemaChat.where(
                          (x) => x.kategori == kat,
                        ))
                          GestureDetector(
                            onTap: () async {
                              await ChatThemeStore.instance.select(t);
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                            child: Container(
                              width: 158,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: t.id == aktif.id
                                    ? K.pilihanBrush
                                    : K.surface,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(
                                        colors: [t.dari, t.ke],
                                      ),
                                    ),
                                    child: t.id == aktif.id
                                        ? Icon(
                                            KyoraIcons.checkCircle,
                                            size: 16,
                                            color: t.teks,
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          t.nama,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: K.text,
                                          ),
                                        ),
                                        Text(
                                          t.deskripsi,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            color: K.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
