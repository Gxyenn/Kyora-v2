import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Satu aksen Kyora — port dari `ui/theme/StyleStore.kt` (8 tema, semua gratis).
class Aksen {
  const Aksen({
    required this.id,
    required this.nama,
    required this.primary,
    required this.glowTop,
    required this.glowBottom,
    required this.actionFrom,
    required this.actionTo,
    required this.bannerFrom,
    required this.bannerTo,
    required this.chatFrom,
    required this.chatTo,
  });
  final String id;
  final String nama;
  final int primary;
  final int glowTop;
  final int glowBottom;
  final int actionFrom;
  final int actionTo;
  final int bannerFrom;
  final int bannerTo;
  final int chatFrom;
  final int chatTo;

  Color get primaryColor => Color(primary);
  Color get glowTopColor => Color(glowTop);
  Color get glowBottomColor => Color(glowBottom);
  Color get actionFromColor => Color(actionFrom);
  Color get actionToColor => Color(actionTo);
  Color get bannerFromColor => Color(bannerFrom);
  Color get bannerToColor => Color(bannerTo);
  Color get chatFromColor => Color(chatFrom);
  Color get chatToColor => Color(chatTo);
}

const List<Aksen> katalogAksen = [
  Aksen(
    id: 'kyora',
    nama: 'Kyora (bawaan)',
    primary: 0xFF9D6BFF,
    glowTop: 0xFF3B1D8F,
    glowBottom: 0xFF7C3AED,
    actionFrom: 0xFF7C3AED,
    actionTo: 0xFF9D6BFF,
    bannerFrom: 0x667C3AED,
    bannerTo: 0x269D6BFF,
    chatFrom: 0x997C3AED,
    chatTo: 0x409D6BFF,
  ),
  Aksen(
    id: 'hutan',
    nama: 'Hutan Pinus',
    primary: 0xFF7BC47F,
    glowTop: 0xFF14532D,
    glowBottom: 0xFFA7F3D0,
    actionFrom: 0xFF16A34A,
    actionTo: 0xFFDCFCE7,
    bannerFrom: 0xFF052E16,
    bannerTo: 0xFFDCFCE7,
    chatFrom: 0xFF4ADE80,
    chatTo: 0xFFA7F3D0,
  ),
  Aksen(
    id: 'laut',
    nama: 'Laut Dalam',
    primary: 0xFF67E8F9,
    glowTop: 0xFF164E63,
    glowBottom: 0xFFA5F3FC,
    actionFrom: 0xFF0891B2,
    actionTo: 0xFFCFFAFE,
    bannerFrom: 0xFF083344,
    bannerTo: 0xFFCFFAFE,
    chatFrom: 0xFF22D3EE,
    chatTo: 0xFFA5F3FC,
  ),
  Aksen(
    id: 'sakura',
    nama: 'Sakura',
    primary: 0xFFF9A8D4,
    glowTop: 0xFF9D174D,
    glowBottom: 0xFFFBCFE8,
    actionFrom: 0xFFDB2777,
    actionTo: 0xFFFCE7F3,
    bannerFrom: 0xFF831843,
    bannerTo: 0xFFFCE7F3,
    chatFrom: 0xFFF472B6,
    chatTo: 0xFFFBCFE8,
  ),
  Aksen(
    id: 'senja',
    nama: 'Senja Jingga',
    primary: 0xFFFDBA74,
    glowTop: 0xFF7C2D12,
    glowBottom: 0xFFFED7AA,
    actionFrom: 0xFFEA580C,
    actionTo: 0xFFFFEDD5,
    bannerFrom: 0xFF431407,
    bannerTo: 0xFFFFEDD5,
    chatFrom: 0xFFFB923C,
    chatTo: 0xFFFED7AA,
  ),
  Aksen(
    id: 'kabut',
    nama: 'Kabut Pagi',
    primary: 0xFFCBD5E1,
    glowTop: 0xFF475569,
    glowBottom: 0xFFE2E8F0,
    actionFrom: 0xFF64748B,
    actionTo: 0xFFF1F5F9,
    bannerFrom: 0xFF1E293B,
    bannerTo: 0xFFF1F5F9,
    chatFrom: 0xFF94A3B8,
    chatTo: 0xFFE2E8F0,
  ),
  Aksen(
    id: 'bara',
    nama: 'Bara Merah',
    primary: 0xFFF87171,
    glowTop: 0xFF7F1D1D,
    glowBottom: 0xFFFECACA,
    actionFrom: 0xFFDC2626,
    actionTo: 0xFFFEE2E2,
    bannerFrom: 0xFF450A0A,
    bannerTo: 0xFFFEE2E2,
    chatFrom: 0xFFEF4444,
    chatTo: 0xFFFECACA,
  ),
  Aksen(
    id: 'emas',
    nama: 'Emas Tua',
    primary: 0xFFFCD34D,
    glowTop: 0xFF78350F,
    glowBottom: 0xFFFDE68A,
    actionFrom: 0xFFB45309,
    actionTo: 0xFFFEF3C7,
    bannerFrom: 0xFF451A03,
    bannerTo: 0xFFFEF3C7,
    chatFrom: 0xFFF59E0B,
    chatTo: 0xFFFDE68A,
  ),
];

final Aksen aksenBawaan = katalogAksen.first;

Aksen aksenById(String? id) =>
    katalogAksen.firstWhere((a) => a.id == id, orElse: () => aksenBawaan);

/// Pengendali tema aktif — padanan `StyleStore` + `ThemeController` di Android.
/// Mengganti aksen di sini membangun ulang seluruh UI karena semua token `K.*`
/// membaca aksen dari [value].
class ThemeController extends ValueNotifier<Aksen> {
  ThemeController() : super(aksenBawaan);

  static final ThemeController instance = ThemeController();
  static const _key = 'kyora_aksen';

  Future<void> load(SharedPreferences preferences) async {
    // Tanpa nilai tersimpan (mis. setelah logout wipe) kembali ke bawaan.
    value = aksenById(preferences.getString(_key));
  }

  Future<void> select(Aksen aksen, {SharedPreferences? preferences}) async {
    if (value.id == aksen.id) return;
    value = aksen;
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.setString(_key, aksen.id);
  }
}

/// Token Kyora — nilai persis `ui/theme/Color.kt` + `StyleStore.kt` Kotlin
/// (token Kotlin menang atas DESIGN.md). Warna bermakna aksen selalu
/// diturunkan dari aksen aktif; warna struktur tetap netral putih transparan.
abstract final class K {
  // Bahasa desain overhaul: latar ungu-navy sangat gelap, kartu besar
  // permukaan SOLID sedikit lebih terang dari latar, tanpa border keras.
  // Nama token lama dipertahankan (dipakai semua layar); nilainya saja
  // yang disetel ulang supaya benar-benar mengikat tampilan.
  static const Color latarAtas = Color(0xFF20153F);
  static const Color latarAtasTengah = Color(0xFF1B1236);
  static const Color latarTengah = Color(0xFF150E2C);
  static const Color latarBawah = Color(0xFF0E0822);

  /// Permukaan sheet/dialog/navbar: solid, setingkat di atas latar.
  static const Color sheetSurface = Color(0xFF211847);
  static const Color kacaDialog = sheetSurface;
  static const Color glassSurface = Color(0xFF251C4E);
  static const Color glassNavSurface = Color(0xFF1E1544);

  /// Permukaan kartu utama: solid ungu-navy terang (dulu kaca putih 5%).
  static const Color kartuTipis = Color(0xFF251C4E);
  static const Color card = kartuTipis;

  /// Isian tombol sekunder & chip idle: solid setingkat di atas kartu.
  static const Color secondary = Color(0xFF32265F);
  static const Color mutedSurface = secondary;

  /// Isian track/chip nonaktif & permukaan paling terang (bukan garis).
  static const Color borderFill = Color(0xFF3D2F73);
  static const Color glassSurfaceSoft = borderFill;
  static const Color surfaceTint = Color(0xFF2A2054);
  static const Color input = Color(0xFF2A2054);
  static const Color kacaIsi = Color(0xFF2A2054);
  static const Color kolomPopup = Color(0xFF2E2360);

  /// Panel gelap tembus pandang di atas gambar/poster.
  static const Color panelGelap = Color(0x660E0822);
  static const Color panelIsi = Color(0xFF2A2054);
  static const Color panelGaris = Color(0xFF3D2F73);

  /// Garis sangat lembut (divider); bahasa baru nyaris tanpa border.
  static const Color hairline = Color(0x14B9A8FF);
  static const Color hairlineSoft = Color(0x0DB9A8FF);
  static const Color sheetBorder = hairline;
  static const Color glassBorder = hairline;
  static const Color kacaGaris = hairline;

  /// Garis lembut khusus kontrol form (checkbox/kolom).
  static const Color garisForm = Color(0x59B9A8FF);

  // Teks: putih keunguan, redup abu-ungu (bukan abu netral).
  static const Color text = Color(0xFFF7F3FF);
  static const Color cardForeground = text;
  static const Color secondaryText = Color(0xFFE3DDF5);
  static const Color muted = Color(0xFFA79BC9);
  static const Color primaryForeground = Color(0xFFFFFFFF);
  static const Color accentForeground = Color(0xFF1B0F38);

  // Semantik (tetap, tidak ikut tema aksen)
  static const Color success = Color(0xFF22C55E);

  /// Emas rank/VIP.
  static const Color gold = Color(0xFFFFB020);
  static const Color emasTerang = Color(0xFFFFD166);

  /// Oranye hangat: aksen sekunder & hadiah/gift.
  static const Color oranye = Color(0xFFFF8A3D);
  static const Color oranyeTerang = Color(0xFFFFB067);
  static const Color rose = Color(0xFFF43F5E);
  static const Color destructive = Color(0xFFEF4444);

  /// Merah tombol popup bahaya.
  static const Color destructiveDeep = Color(0xFFDC2626);
  static const Color admin = Color(0xFF1D9BF0);
  static const Color member = Color(0xFFA79BC9);

  // Alias lama yang dipakai luas di layar.
  static Color get background => latarTengah;
  static Color get surface => kartuTipis;
  static Color get elevated => secondary;
  static Color get border => hairline;

  // --- Token permukaan baru (nama jelas untuk kode overhaul) ---
  /// Kartu besar solid (= [kartuTipis]).
  static const Color permukaanKartu = kartuTipis;

  /// Permukaan terangkat di atas kartu (= [secondary]).
  static const Color permukaanTinggi = secondary;

  /// Permukaan sheet/dialog/navbar (= [sheetSurface]).
  static const Color permukaanSheet = sheetSurface;

  /// Warna label kapital letter-spaced.
  static const Color labelRedup = muted;

  /// Bayangan lembut kartu: hitam keunguan, tanpa border keras.
  static const List<BoxShadow> bayanganKartu = [
    BoxShadow(color: Color(0x400B0620), blurRadius: 24, offset: Offset(0, 10)),
  ];

  /// Bayangan berwarna aksen untuk CTA/tab aktif/navbar.
  static List<BoxShadow> get bayanganAksen => [
    BoxShadow(
      color: action.withValues(alpha: 0.42),
      blurRadius: 20,
      offset: const Offset(0, 8),
    ),
  ];

  static Aksen get aksen => ThemeController.instance.value;

  /// KyoraPrimary/KyoraAccent/KyoraRing/KyoraViolet: aksen terang teks/ikon.
  static Color get accent => aksen.primaryColor;
  static Color get primary => accent;
  static Color get ring => accent;
  static Color get violet => accent;

  /// KyoraAksiIsi/KyoraBiruPopup: isian solid tombol/chip aktif.
  static Color get action => aksen.actionFromColor;
  static Color get aksiIsi => action;
  static Color get biruPopup => action;
  static Color get actionTo => aksen.actionToColor;

  /// Nama lama Kotlin: violetDeep = glowTop, violetSoft = actionTo.
  static Color get violetDeep => aksen.glowTopColor;
  static Color get violetSoft => aksen.actionToColor;
  static Color get glowTop => aksen.glowTopColor;
  static Color get glowBottom => aksen.glowBottomColor;
  static Color get bannerFrom => aksen.bannerFromColor;
  static Color get bannerTo => aksen.bannerToColor;
  static Color get bannerMid => Color.lerp(bannerFrom, bannerTo, 0.5)!;
  static Color get chatFrom => aksen.chatFromColor;
  static Color get chatTo => aksen.chatToColor;
  static Color get chatAccent => accent;

  /// Gradien CTA ungu elektrik: ujung atas dicampur putih 16%.
  // Brush.linearGradient Kotlin: diagonal kiri-atas → kanan-bawah.
  static LinearGradient get primaryBrush => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color.lerp(action, Colors.white, 0.16)!, action],
  );

  /// KyoraIkonBrush: gradien ikon aksen terang → aksen pekat.
  static LinearGradient get ikonBrush => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, action],
  );

  /// kilapBrush: gradien ikon diagonal dua warna.
  static LinearGradient kilapBrush(List<Color> c) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: c,
  );

  /// PaletGradien Kotlin: tiga variasi aksen aktif untuk ikon.
  static List<List<Color>> get paletGradien {
    final p = accent;
    final f = action;
    return [
      [Color.lerp(p, Colors.white, 0.10)!, f],
      [p, Color.lerp(f, Colors.black, 0.18)!],
      [Color.lerp(p, Colors.white, 0.24)!, Color.lerp(f, Colors.white, 0.12)!],
    ];
  }

  /// gradienDari: pilihan stabil dari teks, hashCode String Java/Kotlin.
  static List<Color> gradienDari(String seed) {
    var h = 0;
    for (final unit in seed.codeUnits) {
      h = (31 * h + unit) & 0xFFFFFFFF;
    }
    if (h >= 0x80000000) h -= 0x100000000;
    final palet = paletGradien;
    return palet[(h & 0x7fffffff) % palet.length];
  }

  // --- Ikon: satu bahasa di semua permukaan utama ---
  /// Ikon kecil di dalam baris/chip (hapus di kartu, chevron, info).
  static const double ikonKecil = 19;

  /// Ikon menu/baris daftar (kotak 40dp profil, tombol chat).
  static const double ikonMenu = 22;

  /// Ikon aksi utama: navbar, header, tombol ikon mandiri.
  static const double ikonAksi = 24;

  /// Area sentuh minimum tombol ikon (navbar/chat/header).
  static const double sentuhMin = 48;

  // --- Chat: tenang & selaras latar Home (tanpa tema obrolan) ---
  /// Gelembung pesan sendiri: aksen aktif cukup pekat di atas latar ungu-navy.
  static Color get chatBubbleSendiri => action.withValues(alpha: 0.42);

  /// Gelembung pesan orang lain/pengumuman: permukaan kartu solid.
  static const Color chatBubbleLain = kartuTipis;

  /// Bar/dock input chat: permukaan sheet solid yang sama dengan navbar.
  static const Color chatBar = sheetSurface;

  /// Isian tombol aksi di bar input (stiker/foto/gift): netral.
  static const Color chatAksiIsi = secondary;

  /// Isian panel balas/edit di atas kolom tulis.
  static Color get chatBalasIsi => action.withValues(alpha: 0.22);

  static Color get pilihanBrush => action.withValues(alpha: 0.36);
  static Color get tagIsi => action.withValues(alpha: 0.36);
  static Color get tagTeks => Color.lerp(text, accent, 0.45)!;

  static const LinearGradient latarGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.35, 0.65, 1.0],
    colors: [latarAtas, latarAtasTengah, latarTengah, latarBawah],
  );

  // Skala jarak lega: 4, 8, 12, 16, 20, 24, 28, 32.
  static const double space4 = 4;
  static const double space8 = 8;
  static const double space12 = 12;
  static const double space16 = 16;
  static const double space20 = 20;
  static const double space24 = 24;
  static const double space28 = 28;
  static const double space32 = 32;

  // Radius besar satu bahasa pill: kartu 28-32, baris 24, kolom 20.
  static const double radiusInput = 20;
  static const double radiusBaris = 24;
  static const double radiusKartu = 28;
  static const double radiusKartuBesar = 32;
  static const double radiusListCard = 28;
  static const double radiusPopup = 32;
  static const double radiusSheet = 32;
  static const double radiusPoster = 20;

  /// Radius pill penuh (chip, tombol, navbar, tab aktif).
  static const double radiusPil = 50;

  /// Alias lama; pakai token radius bernama di kode baru.
  static const double space = space24;
  static const double radius = 24.0;

  /// Tinggi standar tombol pill utama & chip.
  static const double tinggiTombol = 54;
  static const double tinggiChip = 40;

  /// Transisi implisit halus 200-300 ms; hormati reduced motion di pemakai.
  static const Duration motion = Duration(milliseconds: 240);
  static const Duration motionCepat = Duration(milliseconds: 200);
  static const Duration motionLambat = Duration(milliseconds: 300);
  static const Curve kurva = Curves.easeOutCubic;

  // --- Skala tipe besar & berani (hierarki jelas, bukan kecil-bold-semua) ---
  /// Judul layar 32 w800.
  static const TextStyle gayaJudulLayar = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w800,
    height: 38 / 32,
    letterSpacing: -0.6,
    color: text,
  );

  /// Nama profil/entitas 30 w800.
  static const TextStyle gayaNama = TextStyle(
    fontSize: 30,
    fontWeight: FontWeight.w800,
    height: 36 / 30,
    letterSpacing: -0.5,
    color: text,
  );

  /// Judul seksi 21 w800.
  static const TextStyle gayaJudulSeksi = TextStyle(
    fontSize: 21,
    fontWeight: FontWeight.w800,
    height: 27 / 21,
    letterSpacing: -0.4,
    color: text,
  );

  /// Angka statistik 22 w800.
  static const TextStyle gayaAngkaStat = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w800,
    height: 28 / 22,
    letterSpacing: -0.3,
    color: text,
  );

  /// Label kapital letter-spaced abu-ungu.
  static const TextStyle gayaLabelKapital = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    height: 15 / 11,
    letterSpacing: 1.6,
    color: muted,
  );

  /// Isi utama 15.
  static const TextStyle gayaBody = TextStyle(
    fontSize: 15,
    height: 22 / 15,
    color: text,
  );

  /// Isi redup 14 abu-ungu.
  static const TextStyle gayaBodyRedup = TextStyle(
    fontSize: 14,
    height: 20 / 14,
    color: muted,
  );

  static ThemeData get theme {
    final aksenAktif = aksen;
    final primary = aksenAktif.primaryColor;
    final actionColor = aksenAktif.actionFromColor;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: Colors.transparent,
      fontFamily: 'PlusJakartaSans',
      colorScheme: ColorScheme.dark(
        primary: primary,
        onPrimary: primaryForeground,
        primaryContainer: primary,
        onPrimaryContainer: primaryForeground,
        secondary: secondary,
        onSecondary: secondaryText,
        tertiary: primary,
        onTertiary: accentForeground,
        surface: sheetSurface,
        onSurface: text,
        surfaceContainerLowest: latarBawah,
        surfaceContainerLow: sheetSurface,
        surfaceContainer: kartuTipis,
        surfaceContainerHigh: secondary,
        surfaceContainerHighest: borderFill,
        onSurfaceVariant: muted,
        error: destructive,
        onError: primaryForeground,
        outline: hairline,
        outlineVariant: hairlineSoft,
        scrim: background,
      ),
      // Skala tipe overhaul: judul besar w800, body 14-15, label kapital
      // letter-spaced; hierarki dari ukuran, bukan bold di semua tempat.
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontSize: 57,
          height: 64 / 57,
          letterSpacing: -0.25,
          color: text,
        ),
        displayMedium: TextStyle(fontSize: 45, height: 52 / 45, color: text),
        displaySmall: TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w800,
          height: 40 / 34,
          letterSpacing: -0.6,
          color: text,
        ),
        headlineLarge: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w800,
          height: 38 / 32,
          letterSpacing: -0.6,
          color: text,
        ),
        headlineMedium: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w800,
          height: 34 / 28,
          letterSpacing: -0.5,
          color: text,
        ),
        headlineSmall: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          height: 30 / 24,
          letterSpacing: -0.4,
          color: text,
        ),
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          height: 26 / 20,
          letterSpacing: -0.3,
          color: text,
        ),
        titleMedium: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          height: 23 / 17,
          letterSpacing: -0.2,
          color: text,
        ),
        titleSmall: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          height: 21 / 15,
          color: text,
        ),
        bodyLarge: TextStyle(fontSize: 15, height: 22 / 15, color: text),
        bodyMedium: TextStyle(fontSize: 14.5, height: 21 / 14.5, color: text),
        bodySmall: TextStyle(fontSize: 13, height: 19 / 13, color: text),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          height: 19 / 14,
          color: text,
        ),
        labelMedium: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          height: 16 / 12,
          letterSpacing: 0.4,
          color: text,
        ),
        labelSmall: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          height: 15 / 11,
          letterSpacing: 0.8,
          color: text,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        foregroundColor: text,
      ),
      dividerColor: hairline,
      dividerTheme: const DividerThemeData(color: hairline, thickness: .5),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: actionColor,
          foregroundColor: Colors.white,
          disabledBackgroundColor: secondary,
          disabledForegroundColor: muted,
          minimumSize: const Size(56, tinggiTombol),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusPil),
          ),
          textStyle: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontSize: 15,
            fontWeight: FontWeight.w800,
            height: 20 / 15,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(56, tinggiTombol),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          foregroundColor: text,
          backgroundColor: secondary,
          side: BorderSide.none,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusPil),
          ),
          textStyle: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      // Ikon bawaan satu ukuran/warna; penyimpangan harus eksplisit per
      // permukaan (semantik: rose = hapus/bahaya, aksen = aktif).
      iconTheme: const IconThemeData(color: text, size: ikonAksi),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(sentuhMin, sentuhMin),
          foregroundColor: text,
          iconSize: ikonAksi,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: input,
        hintStyle: const TextStyle(color: muted),
        labelStyle: const TextStyle(color: muted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusInput),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusInput),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusInput),
          borderSide: BorderSide.none,
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusInput),
          borderSide: BorderSide.none,
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: primary,
        selectionColor: actionColor.withValues(alpha: 0.28),
        selectionHandleColor: primary,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: secondary,
        selectedColor: actionColor.withValues(alpha: 0.42),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
        labelStyle: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: secondaryText,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      checkboxTheme: CheckboxThemeData(
        side: const BorderSide(color: garisForm, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? actionColor : secondary,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: secondary,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusBaris),
        ),
        contentTextStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: text,
        ),
      ),
      // Kartu Material bawaan ikut bahasa kartu besar solid tanpa border.
      cardTheme: CardThemeData(
        color: kartuTipis,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusKartu),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: secondaryText,
        textColor: text,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusBaris),
        ),
        titleTextStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 15.5,
          fontWeight: FontWeight.w700,
          color: text,
        ),
        subtitleTextStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 13,
          height: 18 / 13,
          color: muted,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: sheetSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusPopup),
        ),
        titleTextStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          color: text,
        ),
        contentTextStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 14.5,
          height: 21 / 14.5,
          color: secondaryText,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: sheetSurface,
        modalBackgroundColor: sheetSurface,
        modalBarrierColor: Color(0xA60B0620),
        showDragHandle: true,
        dragHandleColor: Color(0x47FFFFFF),
        dragHandleSize: Size(48, 5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radiusSheet),
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: secondary,
      ),
    );
  }
}

/// Latar halaman Kyora (overhaul): gradasi ungu-navy sangat gelap,
/// semburat aksen lembut di dua sudut, dan bintang/partikel halus global.
/// Bintang diam di tempatnya dan hanya berkelip sangat pelan; hemat karena
/// satu [CustomPaint] di [RepaintBoundary] yang dicat ulang maks. 12 fps.
/// Reduced motion = bintang statis tetap terlihat, tanpa ticker.
class KyoraBackdrop extends StatelessWidget {
  const KyoraBackdrop({super.key, required this.child, this.bintang = true});
  final Widget child;

  /// Matikan hanya untuk permukaan yang sudah ramai gambar (mis. pemutar).
  final bool bintang;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(gradient: K.latarGradient),
    child: Stack(
      fit: StackFit.expand,
      children: [
        if (bintang)
          const IgnorePointer(child: RepaintBoundary(child: _DebuBintang())),
        RepaintBoundary(child: child),
      ],
    ),
  );
}

class _DebuBintang extends StatefulWidget {
  const _DebuBintang();

  @override
  State<_DebuBintang> createState() => _DebuBintangState();
}

class _DebuBintangState extends State<_DebuBintang>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _detik = ValueNotifier(0);
  late final Ticker _ticker = createTicker((lewat) {
    // Dibatasi 12 fps: kelip bintang tidak butuh lebih, baterai hemat.
    _detik.value = (lewat.inMicroseconds * 12 ~/ 1000000) / 12;
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final diam = MediaQuery.disableAnimationsOf(context);
    if (diam && _ticker.isActive) _ticker.stop();
    if (!diam && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _detik.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _PelukisDebu(_detik, K.accent, K.action),
    size: Size.infinite,
  );
}

/// Satu bintang tetap: posisi relatif, jari-jari kecil, fase kelip sendiri.
class _Bintang {
  _Bintang(math.Random r, this.kilau) {
    x = r.nextDouble();
    y = r.nextDouble();
    final u = r.nextDouble();
    radius = kilau ? 1.5 + u * 0.9 : 0.6 + u * u * 1.5;
    fase = r.nextDouble() * 2 * math.pi;
    laju = 0.25 + r.nextDouble() * 0.45;
    alpha = kilau ? 0.5 + r.nextDouble() * 0.3 : 0.18 + r.nextDouble() * 0.42;
    warna = const [
      Color(0xFFFFFFFF),
      Color(0xFFE9E2FF),
      Color(0xFFCDBBFF),
      Color(0xFFB9A8FF),
      Color(0xFFFFD9B0),
    ][r.nextInt(5)];
  }

  /// Bintang besar berpendar silang empat arah (sedikit saja).
  final bool kilau;
  late final double x, y, radius, fase, laju, alpha;
  late final Color warna;
}

final List<_Bintang> _daftarBintang = [
  for (var i = 0; i < 72; i++) _Bintang(math.Random(i * 7919 + 31), false),
  for (var i = 0; i < 7; i++) _Bintang(math.Random(i * 104729 + 7), true),
];

class _PelukisDebu extends CustomPainter {
  _PelukisDebu(this.detik, this.aksen, this.aksi) : super(repaint: detik);
  final ValueNotifier<double> detik;
  final Color aksen;
  final Color aksi;

  void _semburat(Canvas canvas, Offset pusat, double radius, Color warna) {
    final kotak = Rect.fromCircle(center: pusat, radius: radius);
    canvas.drawCircle(
      pusat,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [warna, warna.withValues(alpha: 0)],
        ).createShader(kotak),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = detik.value;
    final lebar = size.width;
    final tinggi = size.height;

    // Semburat ungu lembut: terang di kiri atas, pekat di kanan bawah,
    // sentuhan oranye sangat tipis di kanan atas (aksen sekunder).
    _semburat(
      canvas,
      Offset(lebar * 0.08, -tinggi * 0.06),
      lebar * 0.95,
      aksen.withValues(alpha: 0.16),
    );
    _semburat(
      canvas,
      Offset(lebar * 1.02, tinggi * 0.92),
      lebar * 0.9,
      aksi.withValues(alpha: 0.13),
    );
    _semburat(
      canvas,
      Offset(lebar * 0.96, tinggi * 0.10),
      lebar * 0.55,
      K.oranye.withValues(alpha: 0.05),
    );

    for (final b in _daftarBintang) {
      final kelip = 0.72 + 0.28 * math.sin(t * b.laju + b.fase);
      final a = (b.alpha * kelip).clamp(0.0, 1.0);
      if (a <= 0.01) continue;
      final pusat = Offset(b.x * lebar, b.y * tinggi);
      if (b.kilau) {
        // Pendar silang empat arah yang sangat tipis.
        final jangkau = b.radius * 5.2;
        final cat = Paint()
          ..color = b.warna.withValues(alpha: a * 0.35)
          ..strokeWidth = 1
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          pusat + Offset(-jangkau, 0),
          pusat + Offset(jangkau, 0),
          cat,
        );
        canvas.drawLine(
          pusat + Offset(0, -jangkau),
          pusat + Offset(0, jangkau),
          cat,
        );
        _semburat(
          canvas,
          pusat,
          b.radius * 3.4,
          b.warna.withValues(alpha: a * 0.35),
        );
      }
      canvas.drawCircle(
        pusat,
        b.radius,
        Paint()..color = b.warna.withValues(alpha: a),
      );
    }
  }

  @override
  bool shouldRepaint(_PelukisDebu old) =>
      old.aksen != aksen || old.aksi != aksi;
}

/// Kelas lebar layar Kyora — port `UkuranUi.kt` (KOMPAK/STANDAR/LEBAR/TABLET).
enum KelasLayar { kompak, standar, lebar, tablet }

/// Token ukuran adaptif per kelas lebar; overhaul: padding & navbar lebih
/// lega, tab lebih tinggi. Aman 360dp (kelas standar) dan teks besar.
class KyoraDimens {
  const KyoraDimens({
    required this.kelas,
    required this.lebarLayar,
    required this.paddingLayar,
    required this.lebarMaksKonten,
    this.lebarMaksChat = double.infinity,
    this.kolomGridAnime = 3,
    required this.navBarTinggi,
    required this.navBarPaddingH,
    required this.navBarPaddingV,
    required this.navBarMaksLebar,
    required this.navBarIkon,
    required this.navBarLabelSp,
    this.navBarBobotAktif = 2.3,
    this.tabTinggiMin = 40,
    this.tabFontSp = 12,
    this.chatPaddingH = 16,
    this.chatAvatar = 44,
    this.chatAvatarSlot = 64,
    this.chatMarginLawan = 24,
    this.chatGelembungMaks = double.infinity,
    this.chatGelembungPadH = 12,
    this.chatGelembungPadV = 9,
    this.chatUsernameSp = 15.5,
    this.chatBodySp = 14.5,
    this.chatBodyLineHeight = 21,
    this.chatBadgeSp = 11.5,
    this.chatIdSp = 11,
    this.chatWaktuSp = 11,
    this.chatFotoMaks = 192,
    this.chatKutipanMaks = 216,
    this.chatStiker = 104,
    this.chatStikerVideo = 140,
    this.chatGiftMaks = 264,
    this.chatTombolIkon = 40,
    this.chatInputSp = 14,
    this.chatInputLineHeight = 20,
    this.chatDokPaddingH = 16,
    this.chatDokPaddingV = 10,
    this.giftIkonBanner = 32,
    this.giftIkonKartu = 42,
    this.giftPadKartu = 14,
  });
  final KelasLayar kelas;
  final double lebarLayar;
  final double paddingLayar;
  final double lebarMaksKonten;
  final double lebarMaksChat;
  final int kolomGridAnime;
  final double navBarTinggi;
  final double navBarPaddingH;
  final double navBarPaddingV;
  final double navBarMaksLebar;
  final double navBarIkon;
  final double navBarLabelSp;
  final double navBarBobotAktif;
  final double tabTinggiMin;
  final double tabFontSp;
  final double chatPaddingH;
  final double chatAvatar;
  final double chatAvatarSlot;
  final double chatMarginLawan;
  final double chatGelembungMaks;
  final double chatGelembungPadH;
  final double chatGelembungPadV;
  final double chatUsernameSp;
  final double chatBodySp;
  final double chatBodyLineHeight;
  final double chatBadgeSp;
  final double chatIdSp;
  final double chatWaktuSp;
  final double chatFotoMaks;
  final double chatKutipanMaks;
  final double chatStiker;
  final double chatStikerVideo;
  final double chatGiftMaks;
  final double chatTombolIkon;
  final double chatInputSp;
  final double chatInputLineHeight;
  final double chatDokPaddingH;
  final double chatDokPaddingV;
  final double giftIkonBanner;
  final double giftIkonKartu;
  final double giftPadKartu;

  bool get kompak => kelas == KelasLayar.kompak;
  bool get tablet => kelas == KelasLayar.tablet;

  static KyoraDimens hitung(double lebarDp) {
    if (lebarDp < 360) {
      return KyoraDimens(
        kelas: KelasLayar.kompak,
        lebarLayar: lebarDp,
        paddingLayar: 14,
        lebarMaksKonten: double.infinity,
        lebarMaksChat: double.infinity,
        kolomGridAnime: 3,
        navBarTinggi: 64,
        navBarPaddingH: 12,
        navBarPaddingV: 10,
        navBarMaksLebar: double.infinity,
        navBarIkon: 23,
        navBarLabelSp: 12.5,
        navBarBobotAktif: 2.15,
        tabTinggiMin: 42,
        tabFontSp: 12.5,
        chatPaddingH: 12,
        chatAvatar: 40,
        chatAvatarSlot: 58,
        chatMarginLawan: 14,
        chatGelembungMaks: double.infinity,
        chatGelembungPadH: 11,
        chatGelembungPadV: 8,
        chatUsernameSp: 14.5,
        chatBodySp: 14,
        chatBodyLineHeight: 20,
        chatBadgeSp: 10.5,
        chatIdSp: 10,
        chatWaktuSp: 10.5,
        chatFotoMaks: 168,
        chatKutipanMaks: 176,
        chatStiker: 96,
        chatStikerVideo: 124,
        chatGiftMaks: 236,
        chatTombolIkon: 36,
        chatInputSp: 13.5,
        chatInputLineHeight: 19,
        chatDokPaddingH: 12,
        chatDokPaddingV: 8,
        giftIkonBanner: 28,
        giftIkonKartu: 38,
        giftPadKartu: 12,
      );
    }
    if (lebarDp < 420) {
      return KyoraDimens(
        kelas: KelasLayar.standar,
        lebarLayar: lebarDp,
        paddingLayar: 18,
        lebarMaksKonten: double.infinity,
        lebarMaksChat: double.infinity,
        kolomGridAnime: 3,
        navBarTinggi: 68,
        navBarPaddingH: 16,
        navBarPaddingV: 10,
        navBarMaksLebar: double.infinity,
        navBarIkon: 24,
        navBarLabelSp: 13,
        navBarBobotAktif: 2.3,
        tabTinggiMin: 44,
        tabFontSp: 13,
        chatPaddingH: 16,
        chatAvatar: 44,
        chatAvatarSlot: 64,
        chatMarginLawan: 24,
        chatGelembungMaks: double.infinity,
        chatGelembungPadH: 12,
        chatGelembungPadV: 9,
        chatUsernameSp: 16,
        chatBodySp: 15,
        chatBodyLineHeight: 21,
        chatBadgeSp: 11.5,
        chatIdSp: 11,
        chatWaktuSp: 11,
        chatFotoMaks: 192,
        chatKutipanMaks: 216,
        chatStiker: 104,
        chatStikerVideo: 140,
        chatGiftMaks: 264,
        chatTombolIkon: 40,
        chatInputSp: 14,
        chatInputLineHeight: 20,
        chatDokPaddingH: 16,
        chatDokPaddingV: 10,
        giftIkonBanner: 32,
        giftIkonKartu: 42,
        giftPadKartu: 14,
      );
    }
    if (lebarDp < 600) {
      return KyoraDimens(
        kelas: KelasLayar.lebar,
        lebarLayar: lebarDp,
        paddingLayar: 20,
        lebarMaksKonten: double.infinity,
        lebarMaksChat: 560,
        kolomGridAnime: 3,
        navBarTinggi: 70,
        navBarPaddingH: 18,
        navBarPaddingV: 10,
        navBarMaksLebar: 500,
        navBarIkon: 24,
        navBarLabelSp: 13,
        navBarBobotAktif: 2.3,
        tabTinggiMin: 44,
        tabFontSp: 13,
        chatPaddingH: 18,
        chatAvatar: 46,
        chatAvatarSlot: 68,
        chatMarginLawan: 32,
        chatGelembungMaks: 340,
        chatGelembungPadH: 12,
        chatGelembungPadV: 9,
        chatUsernameSp: 16,
        chatBodySp: 15,
        chatBodyLineHeight: 22,
        chatBadgeSp: 12,
        chatIdSp: 11,
        chatWaktuSp: 11,
        chatFotoMaks: 216,
        chatKutipanMaks: 240,
        chatStiker: 108,
        chatStikerVideo: 144,
        chatGiftMaks: 280,
        chatTombolIkon: 40,
        chatInputSp: 14,
        chatInputLineHeight: 20,
        chatDokPaddingH: 18,
        chatDokPaddingV: 10,
        giftIkonBanner: 32,
        giftIkonKartu: 42,
        giftPadKartu: 14,
      );
    }
    {
      return KyoraDimens(
        kelas: KelasLayar.tablet,
        lebarLayar: lebarDp,
        paddingLayar: 24,
        lebarMaksKonten: 760,
        lebarMaksChat: 640,
        kolomGridAnime: lebarDp >= 840 ? 5 : 4,
        navBarTinggi: 70,
        navBarPaddingH: 20,
        navBarPaddingV: 10,
        navBarMaksLebar: 540,
        navBarIkon: 24,
        navBarLabelSp: 13,
        navBarBobotAktif: 2.3,
        tabTinggiMin: 46,
        tabFontSp: 13.5,
        chatPaddingH: 24,
        chatAvatar: 46,
        chatAvatarSlot: 68,
        chatMarginLawan: 48,
        chatGelembungMaks: 420,
        chatGelembungPadH: 13,
        chatGelembungPadV: 10,
        chatUsernameSp: 16,
        chatBodySp: 15,
        chatBodyLineHeight: 22,
        chatBadgeSp: 12,
        chatIdSp: 11.5,
        chatWaktuSp: 11,
        chatFotoMaks: 240,
        chatKutipanMaks: 280,
        chatStiker: 112,
        chatStikerVideo: 148,
        chatGiftMaks: 296,
        chatTombolIkon: 42,
        chatInputSp: 14.5,
        chatInputLineHeight: 21,
        chatDokPaddingH: 24,
        chatDokPaddingV: 10,
        giftIkonBanner: 34,
        giftIkonKartu: 44,
        giftPadKartu: 16,
      );
    }
  }
}

class KyoraDimensScope extends InheritedWidget {
  const KyoraDimensScope({
    super.key,
    required this.dimens,
    required super.child,
  });
  final KyoraDimens dimens;

  static KyoraDimens of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KyoraDimensScope>()?.dimens ??
      KyoraDimens.hitung(MediaQuery.sizeOf(context).width);

  @override
  bool updateShouldNotify(KyoraDimensScope oldWidget) =>
      oldWidget.dimens.lebarLayar != dimens.lebarLayar ||
      oldWidget.dimens.kelas != dimens.kelas;
}

TextScaler skalaFontAman(TextScaler base) =>
    TextScaler.linear(base.scale(1.0).clamp(0.85, 1.15).toDouble());
