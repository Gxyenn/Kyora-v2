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
    primary: 0xFF7052E8,
    glowTop: 0xFF432CA8,
    glowBottom: 0xFF7052E8,
    actionFrom: 0xFF7052E8,
    actionTo: 0x40FFFFFF,
    bannerFrom: 0x667052E8,
    bannerTo: 0x26FFFFFF,
    chatFrom: 0x997052E8,
    chatTo: 0x40FFFFFF,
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
/// Mengganti aksen/terang/transparansi di sini membangun ulang seluruh UI
/// karena token `K.*` membaca state dari sini dan [KyoraApp] mendengarkan
/// controller ini. Default: gelap (identitas Kyora) + transparansi aktif
/// (Glass). Mode terang hanya mekanisme token untuk diuji area lain;
/// tidak ada UI pemilihnya dan tidak pernah jadi default.
class ThemeController extends ChangeNotifier {
  ThemeController();

  static final ThemeController instance = ThemeController();
  static const _key = 'kyora_aksen';
  static const _keyTransparansi = 'kyora_transparansi';
  static const _keyTerang = 'kyora_terang';

  Aksen _aksen = aksenBawaan;
  Brightness _brightness = Brightness.dark;
  bool _transparansi = true;

  /// Aksen aktif (dulu `ValueNotifier<Aksen>.value`).
  Aksen get value => _aksen;
  Brightness get brightness => _brightness;
  bool get terang => _brightness == Brightness.light;

  /// Sakelar transparansi user: mati = fallback Basic (solid, tanpa blur).
  bool get transparansi => _transparansi;

  Future<void> load(SharedPreferences preferences) async {
    // Tanpa nilai tersimpan (mis. setelah logout wipe) kembali ke bawaan.
    _aksen = aksenById(preferences.getString(_key));
    _transparansi = preferences.getBool(_keyTransparansi) ?? true;
    _brightness = (preferences.getBool(_keyTerang) ?? false)
        ? Brightness.light
        : Brightness.dark;
    notifyListeners();
  }

  Future<void> select(Aksen aksen, {SharedPreferences? preferences}) async {
    if (_aksen.id == aksen.id) return;
    _aksen = aksen;
    notifyListeners();
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.setString(_key, aksen.id);
  }

  Future<void> setTransparansi(
    bool aktif, {
    SharedPreferences? preferences,
  }) async {
    if (_transparansi == aktif) return;
    _transparansi = aktif;
    notifyListeners();
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.setBool(_keyTransparansi, aktif);
  }

  /// Ganti terang/gelap. Untuk uji token light; jangan panggil dari UI
  /// produk sebelum seluruh layar diaudit terang (lihat docs/DESIGN.md).
  Future<void> setBrightness(
    Brightness brightness, {
    SharedPreferences? preferences,
  }) async {
    if (_brightness == brightness) return;
    _brightness = brightness;
    notifyListeners();
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.setBool(_keyTerang, brightness == Brightness.light);
  }

  /// Reset ke bawaan tanpa menyentuh prefs — untuk test.
  void resetUntukTest() {
    _aksen = aksenBawaan;
    _brightness = Brightness.dark;
    _transparansi = true;
    notifyListeners();
  }
}

/// Rasio kontras WCAG dua warna (1–21).
double rasioKontras(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final terang = math.max(la, lb);
  final gelap = math.min(la, lb);
  return (terang + 0.05) / (gelap + 0.05);
}

/// `onColor(fill)` skill §2.1: putih atau hitam murni, yang kontrasnya
/// lebih tinggi. Selalu ≥4.5:1 pada isian solid.
Color onColor(Color fill) =>
    rasioKontras(Colors.white, fill) >= rasioKontras(Colors.black, fill)
    ? Colors.white
    : Colors.black;

/// Warna [dasar] sebagai teks di atas permukaan: dicampur 10% ke putih
/// (gelap) / hitam (terang) berulang sampai kontras ≥4.5 terhadap
/// permukaan terburuk (`#45454B` gelap, `#CECED3` terang) — skill §2.1.
Color teksDiPermukaan(Color dasar, {Brightness brightness = Brightness.dark}) {
  final acuan = brightness == Brightness.dark
      ? const Color(0xFF45454B)
      : const Color(0xFFCECED3);
  final arah = brightness == Brightness.dark ? Colors.white : Colors.black;
  var hasil = dasar.withValues(alpha: 1);
  // 40 langkah 10% selalu sampai ujung (putih/hitam kontras >4.5 vs acuan).
  for (var i = 0; i < 40 && rasioKontras(hasil, acuan) < 4.5; i++) {
    hasil = Color.lerp(hasil, arah, 0.10)!;
  }
  return hasil;
}

/// Level permukaan Kyora (skill §3.2). Satu pintu gambar: `KyoraSurface`.
enum KyoraSurfaceLevel { surface1, surface2, surface3, bar, modal }

/// Hasil resolusi permukaan: warna isian, sigma blur (0 = tanpa blur),
/// warna hairline (null = tanpa garis, gaya Basic), dan bayangan lembut.
class KyoraSurfaceStyle {
  const KyoraSurfaceStyle({
    required this.color,
    required this.blurSigma,
    required this.edgeColor,
    required this.shadow,
  });
  final Color color;
  final double blurSigma;
  final Color? edgeColor;
  final List<BoxShadow> shadow;
  bool get blur => blurSigma > 0;
}

/// Resolusi token permukaan murni (skill §3.2/§3.3): Glass bila
/// [transparansi] aktif, Basic solid bila tidak. Blur hanya bar (24) dan
/// modal (32) — maks dua permukaan blur bersamaan secara desain.
KyoraSurfaceStyle gayaPermukaan(
  KyoraSurfaceLevel level, {
  Brightness brightness = Brightness.dark,
  bool transparansi = true,
}) {
  final gelap = brightness == Brightness.dark;
  final bayangan =
      (level == KyoraSurfaceLevel.bar || level == KyoraSurfaceLevel.modal)
      ? const [
          BoxShadow(
            color: Color(0x59000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ]
      : const <BoxShadow>[];
  if (!transparansi) {
    // Fallback Basic persis skill §3.2, tanpa hairline.
    final warna = switch (level) {
      KyoraSurfaceLevel.surface1 =>
        gelap ? const Color(0xFF23232B) : const Color(0xFFFFFFFF),
      KyoraSurfaceLevel.surface2 =>
        gelap ? const Color(0xFF2C2C35) : const Color(0xFFEBEBF0),
      KyoraSurfaceLevel.surface3 =>
        gelap ? const Color(0xFF373741) : const Color(0xFFDFDFE6),
      KyoraSurfaceLevel.bar || KyoraSurfaceLevel.modal =>
        gelap ? const Color(0xFF17171D) : const Color(0xFFFFFFFF),
    };
    return KyoraSurfaceStyle(
      color: warna,
      blurSigma: 0,
      edgeColor: null,
      shadow: bayangan,
    );
  }
  final dasarBarModal = gelap
      ? const Color(0xFF17171D)
      : const Color(0xFFFFFFFF);
  final warna = switch (level) {
    KyoraSurfaceLevel.surface1 =>
      gelap
          ? const Color.fromRGBO(255, 255, 255, 0.07)
          : const Color.fromRGBO(255, 255, 255, 0.65),
    KyoraSurfaceLevel.surface2 =>
      gelap
          ? const Color.fromRGBO(255, 255, 255, 0.10)
          : const Color.fromRGBO(0, 0, 0, 0.05),
    KyoraSurfaceLevel.surface3 =>
      gelap
          ? const Color.fromRGBO(255, 255, 255, 0.14)
          : const Color.fromRGBO(0, 0, 0, 0.10),
    KyoraSurfaceLevel.bar => dasarBarModal.withValues(
      alpha: gelap ? 0.82 : 0.84,
    ),
    KyoraSurfaceLevel.modal => dasarBarModal.withValues(
      alpha: gelap ? 0.86 : 0.90,
    ),
  };
  return KyoraSurfaceStyle(
    color: warna,
    blurSigma: switch (level) {
      KyoraSurfaceLevel.bar => 24,
      KyoraSurfaceLevel.modal => 32,
      _ => 0,
    },
    edgeColor: gelap
        ? const Color.fromRGBO(255, 255, 255, 0.12)
        : const Color.fromRGBO(0, 0, 0, 0.06),
    shadow: bayangan,
  );
}

/// Token Kyora — redesign ui-konsisten (Glass, lihat docs/DESIGN.md §0).
/// Token peran baru (`accent`/`onAccent`/`accentText`/`surface1`–`modal`/
/// `textPrimary`–`textMuted`/makna) adalah API untuk kode baru. Alias lama
/// dipertahankan memetakan ke token baru supaya layar lama tidak pecah;
/// yang bertanda deprecated jangan dipakai di kode baru. Alias `const`
/// adalah nilai gelap Glass; permukaan yang harus ikut fallback Basic /
/// terang wajib lewat `KyoraSurface` atau getter dinamis `K.surface*`.
abstract final class K {
  static Brightness get brightness => ThemeController.instance.brightness;
  static bool get terang => ThemeController.instance.terang;
  static bool get transparansi => ThemeController.instance.transparansi;
  static Aksen get aksen => ThemeController.instance.value;

  // --- Aksen (theme picker existing; aksen = warna `primary` picker) ---
  /// Isian aksen solid (tombol utama, pil navbar aktif, gelembung sendiri).
  static Color get accent => aksen.primaryColor;

  /// Teks/ikon di atas [accent] — kontras terhitung, selalu ≥4.5.
  static Color get onAccent => onColor(accent);

  /// Aksen sebagai teks/ikon di permukaan — ≥4.5 vs permukaan terburuk.
  static Color get accentText =>
      teksDiPermukaan(accent, brightness: brightness);

  /// Tint aksen terpilih (chip/tag/baris terpilih): 20% gelap, 14% terang.
  static Color get accentTint => accent.withValues(alpha: terang ? 0.14 : 0.20);

  // --- Teks (skill §2.1) ---
  static Color get textPrimary =>
      terang ? const Color(0xFF16161C) : const Color(0xFFF5F5F7);
  static Color get textSecondary =>
      terang ? const Color(0xFF3F404A) : const Color(0xFFDCDCE4);

  /// Hanya di latar/surface1/bar/modal; di surface2/3 pakai primary/secondary.
  static Color get textMuted =>
      terang ? const Color(0xFF50515E) : const Color(0xFFBDBFCB);

  // --- Permukaan (skill §3.2; ikut sakelar transparansi, bukan highContrast
  // — untuk itu pakai KyoraSurface) ---
  static KyoraSurfaceStyle gaya(KyoraSurfaceLevel level) =>
      gayaPermukaan(level, brightness: brightness, transparansi: transparansi);
  static Color get surface1 => gaya(KyoraSurfaceLevel.surface1).color;
  static Color get surface2 => gaya(KyoraSurfaceLevel.surface2).color;
  static Color get surface3 => gaya(KyoraSurfaceLevel.surface3).color;
  static Color get bar => gaya(KyoraSurfaceLevel.bar).color;
  static Color get modal => gaya(KyoraSurfaceLevel.modal).color;

  /// Garis pemisah baris.
  static Color get divider => !transparansi
      ? (terang ? const Color(0xFFE4E4EA) : const Color(0xFF34343E))
      : (terang
            ? const Color.fromRGBO(0, 0, 0, 0.08)
            : const Color.fromRGBO(255, 255, 255, 0.10));

  /// Hairline tepi kartu Glass (null di Basic).
  static Color? get edge => gaya(KyoraSurfaceLevel.surface1).edgeColor;

  /// Scrim di belakang teks putih pada gambar/video.
  static const Color mediaScrim = Color.fromRGBO(0, 0, 0, 0.60);

  /// Scrim modal: hitam 50% gelap, 35% terang.
  static Color get modalScrim =>
      Colors.black.withValues(alpha: terang ? 0.35 : 0.50);

  // --- Latar halaman (skill §3.2) ---
  static Color get backgroundTop =>
      terang ? const Color(0xFFF7F7FA) : const Color(0xFF1A1A21);
  static Color get backgroundMiddle =>
      terang ? const Color(0xFFF2F2F7) : const Color(0xFF141419);
  static Color get backgroundBottom =>
      terang ? const Color(0xFFECECF2) : const Color(0xFF0F0F13);

  /// Gradien latar dengan campuran aksen 4% (skill: 3–5%).
  static LinearGradient get backgroundGradient => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color.lerp(backgroundTop, accent, 0.04)!,
      Color.lerp(backgroundMiddle, accent, 0.04)!,
      Color.lerp(backgroundBottom, accent, 0.04)!,
    ],
  );

  /// Glow aksen sepertiga atas latar, maks 8% (dipakai KyoraBackdrop).
  static const double glowMaks = 0.08;

  // --- Warna makna (skill §2.2; satu warna satu makna) ---
  static const Color success = Color(0xFF22C55E);
  static const Color onSuccess = Color(0xFF0C1F13);
  static const Color warning = Color(0xFFF97316);
  static const Color onWarning = Color(0xFF1F0E00);
  static const Color danger = Color(0xFFDC2626);
  static const Color onDanger = Colors.white;
  static const Color info = Color(0xFF38BDF8);
  static const Color onInfo = Color(0xFF08202D);
  static const Color premium = Color(0xFFF5B301);
  static const Color onPremium = Color(0xFF241A00);

  /// Warna makna sebagai teks/ikon di permukaan (≥4.5), mis. `K.teksMakna(K.danger)`.
  static Color teksMakna(Color makna) =>
      teksDiPermukaan(makna, brightness: brightness);
  static Color get successText => teksMakna(success);
  static Color get warningText => teksMakna(warning);
  static Color get dangerText => teksMakna(danger);
  static Color get infoText => teksMakna(info);
  static Color get premiumText => teksMakna(premium);

  /// Lencana terverifikasi admin / anggota netral — bukan token makna,
  /// dipertahankan apa adanya (data kosmetik, bukan status UI).
  static const Color admin = Color(0xFF1D9BF0);
  static const Color member = Color(0xFF9C97AC);

  // --- Alias lama (deprecated; nilai gelap Glass / peran terdekat) ---
  /// Deprecated: Pakai backgroundTop.
  static const Color latarAtas = Color(0xFF1A1A21);

  /// Deprecated: Pakai backgroundMiddle.
  static const Color latarAtasTengah = Color(0xFF17171D);

  /// Deprecated: Pakai backgroundMiddle.
  static const Color latarTengah = Color(0xFF141419);

  /// Deprecated: Pakai backgroundBottom.
  static const Color latarBawah = Color(0xFF0F0F13);

  /// Basis bar/modal solid (Basic) — permukaan blur lewat KyoraSurface.
  /// Deprecated: Pakai KyoraSurface(level: bar/modal) atau K.bar/K.modal.
  static const Color sheetSurface = Color(0xFF17171D);

  /// Deprecated: Pakai K.modal.
  static const Color kacaDialog = sheetSurface;

  /// Deprecated: Pakai K.modal.
  static const Color glassSurface = sheetSurface;

  /// Deprecated: Pakai K.bar.
  static const Color glassNavSurface = sheetSurface;

  /// Putih 7/10/14% — padanan lama surface1/2/3 gelap Glass.
  /// Deprecated: Pakai K.surface1 / KyoraSurface.
  static const Color kacaTipis = Color.fromRGBO(255, 255, 255, 0.07);

  /// Deprecated: Pakai K.surface2 / KyoraSurface.
  static const Color kacaSedang = Color.fromRGBO(255, 255, 255, 0.10);

  /// Deprecated: Pakai K.surface3 / KyoraSurface.
  static const Color kacaKuat = Color.fromRGBO(255, 255, 255, 0.14);

  /// Deprecated: Pakai K.surface1.
  static const Color kartuTipis = kacaTipis;

  /// Deprecated: Pakai K.surface1.
  static const Color card = kartuTipis;

  /// Deprecated: Pakai K.surface2.
  static const Color secondary = kacaSedang;

  /// Deprecated: Pakai K.surface2.
  static const Color mutedSurface = secondary;

  /// Deprecated: Pakai K.surface3.
  static const Color borderFill = kacaKuat;

  /// Deprecated: Pakai K.surface1.
  static const Color glassSurfaceSoft = kacaTipis;

  /// Deprecated: Pakai K.surface1.
  static const Color surfaceTint = kacaTipis;

  /// Deprecated: Pakai K.surface2.
  static const Color input = kacaSedang;

  /// Deprecated: Pakai K.surface2.
  static const Color kacaIsi = kacaSedang;

  /// Deprecated: Pakai K.surface2.
  static const Color kolomPopup = kacaSedang;

  /// Deprecated: Pakai K.surface2.
  static const Color panelGelap = kacaSedang;

  /// Deprecated: Pakai K.surface1.
  static const Color panelIsi = kacaTipis;

  /// Deprecated: Pakai backgroundGradient.
  static const Color latarPremium = Color(0xFF202128);

  /// Deprecated: Glow maks sekarang K.glowMaks (8%).
  static const double glowClanMaks = glowMaks;

  /// Deprecated: Glow maks sekarang K.glowMaks (8%).
  static const double glowChatMaks = glowMaks;
  static const double scrimProfilDetailMin = 0.60;

  /// Deprecated: Pakai K.edge.
  static const Color panelGaris = Color.fromRGBO(255, 255, 255, 0.12);

  /// Deprecated: Pakai K.edge.
  static const Color hairline = panelGaris;

  /// Deprecated: Pakai K.divider.
  static const Color hairlineSoft = Color.fromRGBO(255, 255, 255, 0.06);

  /// Deprecated: Pakai K.edge.
  static const Color sheetBorder = hairline;

  /// Deprecated: Pakai K.edge.
  static const Color glassBorder = hairline;

  /// Deprecated: Pakai K.edge.
  static const Color kacaGaris = hairline;

  /// Deprecated: Pakai K.divider.
  static const Color garisForm = Color.fromRGBO(255, 255, 255, 0.25);

  /// Deprecated: Pakai K.textPrimary.
  static const Color text = Color(0xFFF5F5F7);

  /// Deprecated: Pakai K.textPrimary.
  static const Color cardForeground = text;

  /// Deprecated: Pakai K.textSecondary.
  static const Color secondaryText = Color(0xFFDCDCE4);

  /// Deprecated: Pakai K.textMuted.
  static const Color muted = Color(0xFFBDBFCB);

  /// Deprecated: Pakai K.onAccent.
  static const Color primaryForeground = Colors.white;

  /// Deprecated: Pakai K.onAccent.
  static const Color accentForeground = Color(0xFF1A1030);

  /// Deprecated: Pakai K.premium.
  static const Color gold = premium;

  /// Dulu warning/muted/leave/error sekaligus; sekarang danger. Peringatan
  /// pakai K.warning, teks galat K.dangerText.
  /// Deprecated: Pakai K.danger/K.warning sesuai makna.
  static const Color rose = danger;

  /// Deprecated: Pakai K.danger.
  static const Color destructive = danger;

  /// Deprecated: Pakai K.danger.
  static const Color destructiveDeep = danger;

  /// Deprecated: Pakai K.backgroundMiddle.
  static Color get background => backgroundMiddle;

  /// Deprecated: Pakai K.surface1.
  static Color get surface => surface1;

  /// Deprecated: Pakai K.surface2.
  static Color get elevated => surface2;

  /// Deprecated: Pakai K.divider.
  static Color get border => divider;

  /// Deprecated: Pakai K.accent (isian) atau K.accentText (teks/ikon).
  static Color get primary => accent;

  /// Deprecated: Pakai K.accentText.
  static Color get ring => accentText;

  /// Deprecated: Pakai K.accent.
  static Color get violet => accent;

  /// Isian solid lama (`actionFrom` picker) — tombol/pil sekarang [accent].
  /// Deprecated: Pakai K.accent.
  static Color get action => aksen.actionFromColor;

  /// Deprecated: Pakai K.accent.
  static Color get aksiIsi => action;

  /// Deprecated: Pakai K.accent.
  static Color get biruPopup => action;
  static Color get actionTo => aksen.actionToColor;

  /// Deprecated: Warna data picker, bukan token UI.
  static Color get violetDeep => aksen.glowTopColor;

  /// Deprecated: Warna data picker, bukan token UI.
  static Color get violetSoft => aksen.actionToColor;
  static Color get glowTop => aksen.glowTopColor;
  static Color get glowBottom => aksen.glowBottomColor;
  static Color get bannerFrom => aksen.bannerFromColor;
  static Color get bannerTo => aksen.bannerToColor;
  static Color get bannerMid => Color.lerp(bannerFrom, bannerTo, 0.5)!;
  static Color get chatFrom => aksen.chatFromColor;
  static Color get chatTo => aksen.chatToColor;

  /// Deprecated: Pakai K.accentText.
  static Color get chatAccent => accentText;

  /// Gradien aksen dekoratif (lencana ikon/banner). Tombol & pil navbar
  /// solid [accent] + [onAccent] supaya kontras pasti di kedua ujung.
  static LinearGradient get primaryBrush => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color.lerp(accent, Colors.white, 0.06)!, accent],
  );

  /// Gradien ikon aksen terang → aksen pekat (dekoratif).
  static LinearGradient get ikonBrush => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accentText, accent],
  );

  static LinearGradient kilapBrush(List<Color> c) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: c,
  );

  /// Tiga variasi aksen aktif untuk ikon dekoratif.
  static List<List<Color>> get paletGradien {
    final p = accent;
    final f = aksen.actionFromColor;
    return [
      [Color.lerp(p, Colors.white, 0.10)!, f],
      [p, Color.lerp(f, Colors.black, 0.18)!],
      [Color.lerp(p, Colors.white, 0.24)!, Color.lerp(f, Colors.white, 0.12)!],
    ];
  }

  /// Pilihan stabil dari teks, hashCode String Java/Kotlin.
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
  static const double ikonKecil = 18;

  /// Ikon menu/baris daftar (kotak 40dp profil, tombol chat).
  static const double ikonMenu = 20;

  /// Ikon aksi utama: navbar, header, tombol ikon mandiri.
  static const double ikonAksi = 22;

  /// Area sentuh minimum tombol ikon (navbar/chat/header).
  static const double sentuhMin = 44;

  // --- Chat: tenang & selaras latar Home (tanpa tema obrolan) ---
  /// Gelembung pesan sendiri: accent solid, teks onAccent (skill §11 chat).
  static Color get chatBubbleSendiri => accent;

  /// Gelembung pesan orang lain: surface1.
  static Color get chatBubbleLain => surface1;

  /// Bar/dock input chat: level bar (blur lewat KyoraSurface).
  static Color get chatBar => bar;

  /// Isian tombol aksi di bar input (stiker/foto/gift): surface2.
  static Color get chatAksiIsi => surface2;

  /// Isian panel balas/edit di atas kolom tulis.
  static Color get chatBalasIsi => accent.withValues(alpha: 0.12);

  /// Deprecated: pakai K.accentTint.
  static Color get pilihanBrush => accentTint;

  /// Deprecated: pakai K.accentTint.
  static Color get tagIsi => accentTint;

  /// Deprecated: pakai K.textPrimary di atas accentTint.
  static Color get tagTeks => textPrimary;

  /// Deprecated: pakai K.backgroundGradient.
  static LinearGradient get latarGradient => backgroundGradient;

  // --- Layout (skill §4) ---
  static const double space4 = 4;
  static const double space8 = 8;
  static const double space12 = 12;
  static const double space16 = 16;
  static const double space24 = 24;
  static const double space32 = 32;

  /// Padding horizontal layar per kelas lebar: <360→12, 360–599→16,
  /// 600–1023→24, ≥1024→32.
  static double paddingLayar(double lebar) => lebar < 360
      ? 12
      : lebar < 600
      ? 16
      : lebar < 1024
      ? 24
      : 32;

  /// Lebar maks konten terpusat: pengaturan/form, bacaan, grid.
  static const double lebarMaksPengaturan = 600;
  static const double lebarMaksBaca = 720;
  static const double lebarMaksGrid = 1200;

  /// Ruang bawah aman: layar navbar vs tanpa navbar.
  static const double ruangBawahNavbar = 96;
  static const double ruangBawahAman = 24;

  // Radius skill §4.
  static const double radiusInput = 14;
  static const double radiusBaris = 18;
  static const double radiusBannerStatus = 18;
  static const double radiusKartu = 22;
  static const double radiusHero = 22;
  static const double radiusPoster = 16;
  static const double radiusMedia = 16;
  static const double radiusListCard = 22; // kartu fitur katalog
  static const double radiusPopup = 28;
  static const double radiusSheet = 30;
  static const double radiusPil = 50;

  /// Deprecated: pakai token jarak/radius bernama.
  static const double space = space24;
  static const double radius = 18.0;

  // Motion skill §12: transisi 140–260 ms, press 0.96 / ketat 0.93.
  static const Duration motionCepat = Duration(milliseconds: 140);
  static const Duration motionStandar = Duration(milliseconds: 200);
  static const Duration motionLambat = Duration(milliseconds: 260);
  static const Duration motion = Duration(milliseconds: 240);
  static const double skalaTekan = 0.96;
  static const double skalaTekanKetat = 0.93;

  /// ThemeData dari token peran; terang/gelap + transparansi mengikuti
  /// [ThemeController]. Default gelap Glass.
  static ThemeData get theme {
    final t = textPrimary;
    final m = textMuted;
    final s1 = surface1;
    final s2 = surface2;
    final s3 = surface3;
    final modalSolid = gayaPermukaan(
      KyoraSurfaceLevel.modal,
      brightness: brightness,
      transparansi: false,
    ).color;
    TextStyle gayaTeks(double ukuran, FontWeight bobot, {double? tinggi}) =>
        TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: ukuran,
          fontWeight: bobot,
          height: tinggi,
          color: t,
        );
    OutlineInputBorder garisInput([Color? warna]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(radiusInput),
      borderSide: warna == null
          ? BorderSide.none
          : BorderSide(color: warna, width: 1.5),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: Colors.transparent,
      fontFamily: 'PlusJakartaSans',
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: accent,
        onPrimary: onAccent,
        primaryContainer: accentTint,
        onPrimaryContainer: t,
        secondary: s2,
        onSecondary: t,
        tertiary: accentText,
        onTertiary: onColor(accentText),
        surface: modalSolid,
        onSurface: t,
        surfaceContainerLowest: modalSolid,
        surfaceContainerLow: s1,
        surfaceContainer: s1,
        surfaceContainerHigh: s2,
        surfaceContainerHighest: s3,
        onSurfaceVariant: m,
        error: danger,
        onError: onDanger,
        outline: divider,
        outlineVariant: divider,
        scrim: modalScrim,
      ),
      // Peran tipografi skill §5 (satu keluarga: Plus Jakarta Sans).
      textTheme: TextTheme(
        displayLarge: gayaTeks(57, FontWeight.w400, tinggi: 64 / 57),
        displayMedium: gayaTeks(45, FontWeight.w400, tinggi: 52 / 45),
        displaySmall: gayaTeks(27, FontWeight.w800, tinggi: 33 / 27),
        headlineLarge: gayaTeks(32, FontWeight.w400, tinggi: 40 / 32),
        headlineMedium: gayaTeks(23, FontWeight.w800, tinggi: 29 / 23),
        headlineSmall: gayaTeks(20, FontWeight.w800, tinggi: 26 / 20),
        titleLarge: gayaTeks(18, FontWeight.w800, tinggi: 24 / 18),
        titleMedium: gayaTeks(15.5, FontWeight.w700, tinggi: 21 / 15.5),
        titleSmall: gayaTeks(14, FontWeight.w600, tinggi: 19 / 14),
        bodyLarge: gayaTeks(15, FontWeight.w400, tinggi: 22 / 15),
        bodyMedium: gayaTeks(14, FontWeight.w400, tinggi: 20 / 14),
        bodySmall: gayaTeks(13, FontWeight.w400, tinggi: 18 / 13),
        labelLarge: gayaTeks(14, FontWeight.w700, tinggi: 18 / 14),
        labelMedium: gayaTeks(11.5, FontWeight.w600, tinggi: 16 / 11.5),
        labelSmall: gayaTeks(11, FontWeight.w600, tinggi: 14 / 11),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        foregroundColor: t,
      ),
      dividerColor: divider,
      dividerTheme: DividerThemeData(color: divider, thickness: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          disabledBackgroundColor: s2,
          disabledForegroundColor: m,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusPil),
          ),
          textStyle: gayaTeks(14, FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: t,
          backgroundColor: s2,
          side: BorderSide.none,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusPil),
          ),
          textStyle: gayaTeks(14, FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accentText,
          textStyle: gayaTeks(14, FontWeight.w700),
        ),
      ),
      iconTheme: IconThemeData(color: t, size: ikonAksi),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(sentuhMin, sentuhMin),
          foregroundColor: t,
          iconSize: ikonAksi,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: s2,
        hintStyle: TextStyle(color: m),
        labelStyle: TextStyle(color: m),
        floatingLabelStyle: TextStyle(color: accentText),
        errorStyle: TextStyle(color: dangerText, fontSize: 11.5),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: garisInput(),
        enabledBorder: garisInput(),
        focusedBorder: garisInput(accent),
        errorBorder: garisInput(danger),
        focusedErrorBorder: garisInput(danger),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accentText,
        selectionColor: accentTint,
        selectionHandleColor: accentText,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: s2,
        selectedColor: accentTint,
        checkmarkColor: accentText,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusPil),
        ),
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: t,
        ),
        padding: const EdgeInsets.all(8),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? accent : null,
        ),
        checkColor: WidgetStatePropertyAll(onAccent),
        side: BorderSide(color: divider, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? onAccent : m,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? accent : s2,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      // Toast bawaan menyerupai KyoraToast (bar solid, radius 16).
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: gayaPermukaan(
          KyoraSurfaceLevel.bar,
          brightness: brightness,
          transparansi: false,
        ).color,
        contentTextStyle: TextStyle(color: t, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      // Dialog/sheet mentah: modal Basic solid. Komponen Kyora memakai
      // KyoraSurface modal (blur) di atas latar transparan sendiri.
      dialogTheme: DialogThemeData(
        backgroundColor: modalSolid,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusPopup),
        ),
        titleTextStyle: gayaTeks(15.5, FontWeight.w700),
        contentTextStyle: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 13,
          height: 18 / 13,
          color: m,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: modalSolid,
        modalBackgroundColor: modalSolid,
        modalBarrierColor: modalScrim,
        showDragHandle: true,
        dragHandleColor: m.withValues(alpha: 0.5),
        dragHandleSize: const Size(44, 4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radiusSheet),
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accentText,
        linearTrackColor: s2,
      ),
    );
  }
}

/// Peran tipografi Kyora (skill §5) — satu keluarga Plus Jakarta Sans.
/// Warna mengikuti token teks aktif; timpa lewat `copyWith(color: ...)`
/// hanya dengan token makna/aksen.
abstract final class KyoraTeks {
  static TextStyle _gaya(double ukuran, FontWeight bobot, Color warna) =>
      TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: ukuran,
        fontWeight: bobot,
        color: warna,
      );

  /// Judul halaman 22 ExtraBold.
  static TextStyle get headline => _gaya(22, FontWeight.w800, K.textPrimary);

  /// Judul seksi 16 ExtraBold.
  static TextStyle get judulSeksi => _gaya(16, FontWeight.w800, K.textPrimary);

  /// Judul popup/sheet 15.5 Bold.
  static TextStyle get judulPopup =>
      _gaya(15.5, FontWeight.w700, K.textPrimary);

  /// Judul baris daftar 14 SemiBold (satu baris, elipsis).
  static TextStyle get judulBaris => _gaya(14, FontWeight.w600, K.textPrimary);

  /// Label tombol 14 Bold.
  static TextStyle get tombol => _gaya(14, FontWeight.w700, K.textPrimary);

  /// Isi 14; bacaan panjang pakai [bodyPanjang] 16.
  static TextStyle get body => _gaya(14, FontWeight.w400, K.textPrimary);
  static TextStyle get bodyPanjang => _gaya(16, FontWeight.w400, K.textPrimary);
  static TextStyle get bodyKecil => _gaya(13, FontWeight.w400, K.textSecondary);

  /// Keterangan/subjudul baris 12 muted (maks dua baris).
  static TextStyle get caption => _gaya(12, FontWeight.w400, K.textMuted);

  /// Label grup daftar §8: 11.5 SemiBold muted.
  static TextStyle get labelGrup => _gaya(11.5, FontWeight.w600, K.textMuted);

  /// Lencana kecil 11 SemiBold.
  static TextStyle get badge => _gaya(11, FontWeight.w600, K.textPrimary);

  /// Angka tabular untuk harga/saldo/tabel: `KyoraTeks.angka` atau
  /// `style.copyWith(fontFeatures: KyoraTeks.fiturAngkaTabular)`.
  static const List<FontFeature> fiturAngkaTabular = [
    FontFeature.tabularFigures(),
  ];
  static TextStyle get angka => _gaya(
    14,
    FontWeight.w600,
    K.textPrimary,
  ).copyWith(fontFeatures: fiturAngkaTabular);
}

/// Latar halaman Kyora: gradien token + campuran aksen 4% + glow aksen
/// ≤8% di sepertiga atas (skill §3.2) + debu bintang lembut (gelap saja).
class KyoraBackdrop extends StatelessWidget {
  const KyoraBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(gradient: K.backgroundGradient),
    child: Stack(
      fit: StackFit.expand,
      children: [
        // Glow aksen satu, sepertiga atas, maks 8% (skill §3.2).
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -1.15),
                radius: 1.1,
                colors: [
                  K.accent.withValues(alpha: K.glowMaks),
                  K.accent.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
        if (!K.terang)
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
    alpha = 0.16 + r.nextDouble() * 0.26;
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
  24,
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
    this.chatUsernameSp = 14,
    this.chatBodySp = 14,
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
        chatUsernameSp: 14,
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
        chatUsernameSp: 14,
        chatBodySp: 14,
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
        paddingLayar: 16,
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
        chatUsernameSp: 14,
        chatBodySp: 14,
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
        paddingLayar: lebarDp >= 1024 ? 32 : 24,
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
        chatUsernameSp: 14,
        chatBodySp: 14,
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
