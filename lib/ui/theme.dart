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
    primary: 0xFF8A6CFF,
    glowTop: 0xFF3D2A9E,
    glowBottom: 0xFF7C5CFF,
    actionFrom: 0xFF7C5CFF,
    actionTo: 0xFFA58CFF,
    bannerFrom: 0x667C5CFF,
    bannerTo: 0x269E86FF,
    chatFrom: 0x997C5CFF,
    chatTo: 0x409E86FF,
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
  // Latar & permukaan — bahasa glass gelap ungu-navy (referensi pengguna).
  // Nama token lama dipertahankan agar seluruh layar ikut selaras.
  static const Color latarAtas = Color(0xFF1B1640);
  static const Color latarAtasTengah = Color(0xFF17133A);
  static const Color latarTengah = Color(0xFF13102D);
  static const Color latarBawah = Color(0xFF0F0D1F);
  static const Color sheetSurface = Color(0xE614122A);
  static const Color kacaDialog = sheetSurface;
  static const Color glassSurface = Color(0xFF1E1944);
  static const Color glassNavSurface = Color(0xD91A1638);

  /// KyoraCard / KyoraKartuTipis: kaca putih lembut 8%.
  static const Color kartuTipis = Color(0x16FFFFFF);
  static const Color card = kartuTipis;

  /// KyoraSecondary / KyoraMuted: isian tombol sekunder & chip idle.
  static const Color secondary = Color(0x1FFFFFFF);
  static const Color mutedSurface = secondary;

  /// KyoraBorder (isian track/chip nonaktif, BUKAN garis) / GlassSurfaceSoft.
  static const Color borderFill = Color(0x26FFFFFF);
  static const Color glassSurfaceSoft = borderFill;
  static const Color surfaceTint = Color(0x14FFFFFF);
  static const Color input = Color(0x1AFFFFFF);
  static const Color kacaIsi = Color(0x1AFFFFFF);
  static const Color kolomPopup = Color(0x17FFFFFF);
  static const Color panelGelap = Color(0x1AFFFFFF);
  static const Color panelIsi = Color(0x14FFFFFF);
  static const Color panelGaris = Color(0x1FFFFFFF);
  static const Color hairline = Color(0x14FFFFFF);
  static const Color hairlineSoft = Color(0x0AFFFFFF);
  static const Color sheetBorder = hairline;
  static const Color glassBorder = hairline;
  static const Color kacaGaris = hairline;

  /// Garis khusus: hanya untuk fokus/outline/tombol bergaris, bukan default kartu.
  static const Color borderKhusus = Color(0x33FFFFFF);

  /// KyoraGarisForm: garis lembut khusus kontrol form (checkbox/kolom).
  static const Color garisForm = Color(0x40FFFFFF);

  // --- Bahasa glass terpadu ---
  /// Isian kaca transparan untuk kartu & baris (tanpa blur, hemat GPU).
  static const Color glassFill = Color(0x14FFFFFF);
  static const Color glassFillStrong = Color(0x1FFFFFFF);
  static const Color glassSheet = Color(0xE614122A);
  static const Color glassPopup = Color(0xF014122A);
  static const Color glassHighlight = Color(0x24FFFFFF);

  /// Gradien kaca lembut kiri-atas ke kanan-bawah (sheen tipis, tanpa border).
  static const LinearGradient glassGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x1FFFFFFF), Color(0x0AFFFFFF)],
  );

  /// Gradien permukaan sheet/popup/navbar yang lebih pekat agar teks terbaca.
  static const LinearGradient glassSheetGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xF21E1942), Color(0xF2100E24)],
  );

  /// Bayangan lembut kartu & elemen melayang (tanpa garis tepi).
  static const List<BoxShadow> bayanganLembut = [
    BoxShadow(color: Color(0x380A071C), blurRadius: 24, offset: Offset(0, 10)),
  ];
  static const List<BoxShadow> bayanganPopup = [
    BoxShadow(color: Color(0x66080518), blurRadius: 40, offset: Offset(0, 18)),
  ];
  static List<BoxShadow> get bayanganAksen => [
    BoxShadow(
      color: action.withValues(alpha: 0.42),
      blurRadius: 20,
      offset: const Offset(0, 8),
    ),
  ];

  // Teks. `muted` = KyoraMutedForeground setelah turunkanWarnaPermukaan()
  // (nilai awal 0xFFA1ADC4 selalu ditimpa 0xFFAAB4C8 saat tema dimuat).
  static const Color text = Color(0xFFF7F4FF);
  static const Color cardForeground = text;
  static const Color secondaryText = Color(0xFFDDD6F5);
  static const Color muted = Color(0xFFA9A0C7);
  static const Color primaryForeground = Color(0xFFFFFFFF);
  static const Color accentForeground = Color(0xFF1A1030);

  // Semantik (tetap, tidak ikut tema)
  static const Color success = Color(0xFF22C55E);
  static const Color gold = Color(0xFFF5B301);
  static const Color rose = Color(0xFFF43F5E);
  static const Color destructive = Color(0xFFEF4444);

  /// Merah tombol popup bahaya (`KyoraAlertDialog(bahaya = true)`).
  static const Color destructiveDeep = Color(0xFFDC2626);
  static const Color admin = Color(0xFF1D9BF0);
  static const Color member = Color(0xFFA9A0C7);

  // Alias lama yang dipakai luas di layar.
  static Color get background => latarTengah;
  static Color get surface => kartuTipis;
  static Color get elevated => secondary;
  static Color get border => hairline;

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

  /// KyoraPrimaryBrush: actionFrom dicampur putih 6% di ujung atas.
  // Brush.linearGradient Kotlin: diagonal kiri-atas → kanan-bawah.
  static LinearGradient get primaryBrush => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color.lerp(action, Colors.white, 0.18)!, action],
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

  /// Gradien chip genre yang hidup namun tetap senada dengan glass gelap.
  static const List<List<Color>> _paletGenre = [
    [Color(0xFFFF6B6B), Color(0xFFD93D5A)],
    [Color(0xFF2EC4B6), Color(0xFF158F86)],
    [Color(0xFFFFC857), Color(0xFFE09F1F)],
    [Color(0xFF5B8DEF), Color(0xFF3562C4)],
    [Color(0xFFB36BFF), Color(0xFF7C3AED)],
    [Color(0xFFFF8A5B), Color(0xFFD95B2E)],
    [Color(0xFF43D6A0), Color(0xFF1F9E73)],
    [Color(0xFF6EC6FF), Color(0xFF2C8BD1)],
  ];

  static List<Color> genreGradient(String seed) {
    var h = 0;
    for (final unit in seed.toLowerCase().codeUnits) {
      h = (31 * h + unit) & 0x7fffffff;
    }
    return _paletGenre[h % _paletGenre.length];
  }

  // --- Ikon: satu bahasa di semua permukaan utama ---
  /// Ikon kecil di dalam baris/chip (hapus di kartu, chevron, info).
  static const double ikonKecil = 18;

  /// Ikon menu/baris daftar (kotak 40dp profil, tombol chat).
  static const double ikonMenu = 20;

  /// Ikon aksi utama: navbar, header, tombol ikon mandiri.
  static const double ikonAksi = 22;

  /// Area sentuh minimum tombol ikon (navbar/chat/header).
  static const double sentuhMin = 44;

  // --- Chat: tenang & selaras latar Home (tanpa tema obrolan) ---
  /// Gelembung pesan sendiri: aksen aktif transparan, bukan gradien tema.
  static Color get chatBubbleSendiri => action.withValues(alpha: 0.20);

  /// Gelembung pesan orang lain/pengumuman: kaca putih tipis kartu.
  static const Color chatBubbleLain = kartuTipis;

  /// Bar/dock input chat: permukaan sheet solid yang sama dengan navbar.
  static const Color chatBar = sheetSurface;

  /// Isian tombol aksi di bar input (stiker/foto/gift): netral.
  static const Color chatAksiIsi = secondary;

  /// Isian panel balas/edit di atas kolom tulis.
  static Color get chatBalasIsi => action.withValues(alpha: 0.12);

  static Color get pilihanBrush => action.withValues(alpha: 0.28);
  static Color get tagIsi => action.withValues(alpha: 0.30);
  static Color get tagTeks => Color.lerp(text, accent, 0.35)!;

  static const LinearGradient latarGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.35, 0.65, 1.0],
    colors: [latarAtas, latarAtasTengah, latarTengah, latarBawah],
  );

  // Skala jarak DESIGN.md §3: 4, 8, 12, 16, 24.
  static const double space4 = 4;
  static const double space8 = 8;
  static const double space12 = 12;
  static const double space16 = 16;
  static const double space20 = 20;
  static const double space24 = 24;
  static const double space28 = 28;
  static const double space32 = 32;

  // Radius terpadu: kartu besar glass, pill untuk aksi/chip.
  static const double radiusKecil = 12;
  static const double radiusInput = 16;
  static const double radiusBaris = 18;
  static const double radiusKartu = 24;
  static const double radiusListCard = 24;
  static const double radiusPopup = 28;
  static const double radiusSheet = 30;
  static const double radiusPil = 50;

  /// Alias lama; pakai token radius bernama di kode baru.
  static const double space = space24;
  static const double radius = 20.0;

  /// Transisi DESIGN.md §11 + sistem animasi glass.
  static const Duration motionCepat = Duration(milliseconds: 160);
  static const Duration motion = Duration(milliseconds: 240);
  static const Duration motionLambat = Duration(milliseconds: 340);
  static const Curve kurva = Curves.easeOutCubic;

  static ThemeData get theme {
    final aksenAktif = aksen;
    final primary = aksenAktif.primaryColor;
    final actionColor = aksenAktif.actionFromColor;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: Colors.transparent,
      fontFamily: 'PlusJakartaSans',
      // Persis darkColorScheme di Theme.kt.
      colorScheme: ColorScheme.dark(
        primary: primary,
        onPrimary: primaryForeground,
        primaryContainer: primary,
        onPrimaryContainer: primaryForeground,
        secondary: secondary,
        onSecondary: secondaryText,
        tertiary: primary,
        onTertiary: accentForeground,
        surface: kacaDialog,
        onSurface: text,
        surfaceContainerLowest: kacaDialog,
        surfaceContainerLow: kacaDialog,
        surfaceContainer: kacaDialog,
        surfaceContainerHigh: kacaDialog,
        surfaceContainerHighest: latarAtas,
        // surfaceVariant Kotlin (KyoraMuted) deprecated di Flutter;
        // onSurfaceVariant tetap muted persis Theme.kt.
        onSurfaceVariant: muted,
        error: destructive,
        onError: primaryForeground,
        outline: hairline,
        outlineVariant: hairlineSoft,
        scrim: background,
      ),
      // Persis KyoraTypography Theme.kt (display/headlineLarge = bawaan
      // Material3 yang hanya diganti fontFamily-nya di Kotlin).
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontSize: 57,
          height: 64 / 57,
          letterSpacing: -0.25,
          color: text,
        ),
        displayMedium: TextStyle(fontSize: 45, height: 52 / 45, color: text),
        displaySmall: TextStyle(
          fontSize: 27,
          fontWeight: FontWeight.w800,
          height: 33 / 27,
          letterSpacing: -0.5,
          color: text,
        ),
        headlineLarge: TextStyle(fontSize: 32, height: 40 / 32, color: text),
        headlineMedium: TextStyle(
          fontSize: 23,
          fontWeight: FontWeight.w800,
          height: 29 / 23,
          letterSpacing: -0.4,
          color: text,
        ),
        headlineSmall: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          height: 26 / 20,
          letterSpacing: -0.3,
          color: text,
        ),
        titleLarge: TextStyle(
          fontSize: 18.5,
          fontWeight: FontWeight.w700,
          height: 25 / 18.5,
          letterSpacing: -0.2,
          color: text,
        ),
        titleMedium: TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.w700,
          height: 21 / 15.5,
          letterSpacing: -0.1,
          color: text,
        ),
        titleSmall: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          height: 19 / 13.5,
          color: text,
        ),
        bodyLarge: TextStyle(fontSize: 15, height: 22 / 15, color: text),
        bodyMedium: TextStyle(fontSize: 14, height: 20 / 14, color: text),
        bodySmall: TextStyle(fontSize: 12.5, height: 18 / 12.5, color: text),
        labelLarge: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          height: 18 / 13,
          color: text,
        ),
        labelMedium: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          height: 16 / 11.5,
          color: text,
        ),
        labelSmall: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          height: 14 / 10.5,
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
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(50),
          ),
          textStyle: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            height: 18 / 13,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: text,
          backgroundColor: secondary,
          side: BorderSide.none,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(50),
          ),
          textStyle: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontSize: 13,
            fontWeight: FontWeight.w700,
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
          horizontal: 16,
          vertical: 16,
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
          borderSide: BorderSide(
            color: K.accent.withValues(alpha: .55),
            width: 1,
          ),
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
        selectedColor: actionColor.withValues(alpha: 0.28),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
        labelStyle: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: secondaryText,
        ),
        padding: const EdgeInsets.all(8),
      ),
      checkboxTheme: CheckboxThemeData(
        side: const BorderSide(color: garisForm, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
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
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: sheetSurface,
        contentTextStyle: TextStyle(color: text),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusPopup),
        ),
        titleTextStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: text,
        ),
        contentTextStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 12,
          height: 18 / 12,
          color: muted,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: glassSheet,
        modalBackgroundColor: glassSheet,
        elevation: 0,
        modalElevation: 0,
        // Scrim KyoraSheet Kotlin: hitam 60%.
        modalBarrierColor: Color(0x99000000),
        showDragHandle: true,
        // KyoraDragHandle: 44x4, putih 22%.
        dragHandleColor: Color(0x38FFFFFF),
        dragHandleSize: Size(44, 4),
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

/// Latar halaman Kyora, sama dengan Kotlin: gradasi `LatarKyora` yang netral
/// ditambah partikel debu bintang (`BubbleFall.kt`). Tanpa semburat aksen.
class KyoraBackdrop extends StatelessWidget {
  const KyoraBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(gradient: K.latarGradient),
    child: Stack(
      fit: StackFit.expand,
      children: [
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-.75, -.85),
                radius: 1.15,
                colors: [Color(0x407A5CFF), Color(0x00000000)],
              ),
            ),
          ),
        ),
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(.85, .95),
                radius: 1.1,
                colors: [Color(0x2E3B6BFF), Color(0x00000000)],
              ),
            ),
          ),
        ),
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
    // Dibatasi 30 fps, sama seperti versi Kotlin.
    _detik.value = (lewat.inMicroseconds * 30 ~/ 1000000) / 30;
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
  Widget build(BuildContext context) =>
      CustomPaint(painter: _PelukisDebu(_detik), size: Size.infinite);
}

class _Debu {
  _Debu(math.Random r) {
    x = r.nextDouble();
    awal = r.nextDouble();
    final u = r.nextDouble();
    radius = 0.8 + u * u * u * 3.4;
    kecepatan = 2.5 + r.nextDouble() * 6;
    ayun = 3 + r.nextDouble() * 9;
    frek = 0.15 + r.nextDouble() * 0.3;
    kedip = 0.35 + r.nextDouble() * 0.9;
    fase = r.nextDouble() * 2 * math.pi;
    alpha = 0.22 + r.nextDouble() * 0.32;
    warna = const [
      Color(0xFFFFFFFF),
      Color(0xFFE6E1FF),
      Color(0xFFC9C2FF),
      Color(0xFFB4B8FF),
    ][r.nextInt(4)];
  }

  late final double x, awal, radius, kecepatan, ayun, frek, kedip, fase, alpha;
  late final Color warna;
}

final List<_Debu> _daftarDebu = List.generate(
  42,
  (i) => _Debu(math.Random(i * 7919 + 31)),
);

class _PelukisDebu extends CustomPainter {
  _PelukisDebu(this.detik) : super(repaint: detik);
  final ValueNotifier<double> detik;

  @override
  void paint(Canvas canvas, Size size) {
    final t = detik.value;
    final h = size.height;
    if (h <= 0) return;
    for (final p in _daftarDebu) {
      final r = p.radius;
      final siklus = h + 6 * r;
      final laju = p.kecepatan * (0.8 + p.radius * 0.14);
      final y = h + 3 * r - ((p.awal * siklus + t * laju) % siklus);
      final x =
          p.x * size.width +
          (math.sin(t * p.frek + p.fase) +
                  0.35 * math.sin(t * p.frek * 2.3 + p.fase * 1.7)) *
              p.ayun;
      final jarak = (math.min(y + 2 * r, h - y + 2 * r) / (h * 0.16)).clamp(
        0.0,
        1.0,
      );
      final tepi = jarak * jarak * (3 - 2 * jarak);
      final kelip = 0.72 + 0.28 * math.sin(t * p.kedip * 0.8 + p.fase);
      final a = p.alpha * tepi * kelip;
      if (a <= 0.01) continue;
      final pusat = Offset(x, y);
      if (p.radius > 3) {
        final halo = Rect.fromCircle(center: pusat, radius: r * 3.2);
        canvas.drawCircle(
          pusat,
          r * 3.2,
          Paint()
            ..shader = RadialGradient(
              colors: [
                p.warna.withValues(alpha: a * 0.6),
                p.warna.withValues(alpha: a * 0.21),
                p.warna.withValues(alpha: 0),
              ],
              stops: const [0, 0.45, 1],
            ).createShader(halo),
        );
      }
      canvas.drawCircle(
        pusat,
        r,
        Paint()..color = p.warna.withValues(alpha: a),
      );
    }
  }

  @override
  bool shouldRepaint(_PelukisDebu oldDelegate) => false;
}

/// Kelas lebar layar Kyora — port `UkuranUi.kt` (KOMPAK/STANDAR/LEBAR/TABLET).
enum KelasLayar { kompak, standar, lebar, tablet }

/// Token ukuran adaptif — port penuh `UkuranUi.kt` (nilai per kelas persis).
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
        paddingLayar: 12,
        lebarMaksKonten: double.infinity,
        lebarMaksChat: double.infinity,
        kolomGridAnime: 3,
        navBarTinggi: 60,
        navBarPaddingH: 10,
        navBarPaddingV: 8,
        navBarMaksLebar: double.infinity,
        navBarIkon: 20,
        navBarLabelSp: 11.5,
        navBarBobotAktif: 2.15,
        tabTinggiMin: 38,
        tabFontSp: 11.5,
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
        paddingLayar: 16,
        lebarMaksKonten: double.infinity,
        lebarMaksChat: double.infinity,
        kolomGridAnime: 3,
        navBarTinggi: 64,
        navBarPaddingH: 14,
        navBarPaddingV: 10,
        navBarMaksLebar: double.infinity,
        navBarIkon: 22,
        navBarLabelSp: 12,
        navBarBobotAktif: 2.3,
        tabTinggiMin: 40,
        tabFontSp: 12,
        chatPaddingH: 16,
        chatAvatar: 44,
        chatAvatarSlot: 64,
        chatMarginLawan: 24,
        chatGelembungMaks: double.infinity,
        chatGelembungPadH: 12,
        chatGelembungPadV: 9,
        chatUsernameSp: 15.5,
        chatBodySp: 14.5,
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
        paddingLayar: 18,
        lebarMaksKonten: double.infinity,
        lebarMaksChat: 560,
        kolomGridAnime: 3,
        navBarTinggi: 64,
        navBarPaddingH: 16,
        navBarPaddingV: 10,
        navBarMaksLebar: 480,
        navBarIkon: 22,
        navBarLabelSp: 12,
        navBarBobotAktif: 2.3,
        tabTinggiMin: 40,
        tabFontSp: 12,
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
        navBarTinggi: 64,
        navBarPaddingH: 20,
        navBarPaddingV: 10,
        navBarMaksLebar: 520,
        navBarIkon: 22,
        navBarLabelSp: 12.5,
        navBarBobotAktif: 2.3,
        tabTinggiMin: 42,
        tabFontSp: 12.5,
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
