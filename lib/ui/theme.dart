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
/// Mengganti aksen di sini membangun ulang seluruh UI karena semua token `K.*`
/// membaca aksen dari [value].
class ThemeController extends ValueNotifier<Aksen> {
  ThemeController() : super(aksenBawaan);

  static final ThemeController instance = ThemeController();
  static const _key = 'kyora_aksen';

  Future<void> load(SharedPreferences preferences) async {
    final id = preferences.getString(_key);
    if (id != null) value = aksenById(id);
  }

  Future<void> select(Aksen aksen, {SharedPreferences? preferences}) async {
    if (value.id == aksen.id) return;
    value = aksen;
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.setString(_key, aksen.id);
  }
}

/// Token warna Kyora — mengikuti DESIGN.md §2 dan `ui/theme/Color.kt`.
abstract final class K {
  // Latar & permukaan
  static const Color latarAtas = Color(0xFF1C1A24);
  static const Color latarAtasTengah = Color(0xFF1A1822);
  static const Color latarTengah = Color(0xFF16151D);
  static const Color latarBawah = Color(0xFF111017);
  static const Color sheetSurface = Color(0xFF141319);
  static const Color input = Color(0x1AFFFFFF);
  static const Color kolomPopup = Color(0x17FFFFFF);
  static const Color panelGelap = Color(0x1AFFFFFF);
  static const Color panelIsi = Color(0x14FFFFFF);
  static const Color hairline = Color(0x1FFFFFFF);
  static const Color hairlineSoft = Color(0x0FFFFFFF);

  // Teks
  static const Color text = Color(0xFFF5F4F8);
  static const Color secondaryText = Color(0xFFD8D4E4);
  static const Color muted = Color(0xFFAAB4C8);
  static const Color primaryForeground = Color(0xFFFFFFFF);

  // Semantik (tetap, tidak ikut tema)
  static const Color success = Color(0xFF22C55E);
  static const Color gold = Color(0xFFF5B301);
  static const Color rose = Color(0xFFF43F5E);
  static const Color destructive = Color(0xFFEF4444);
  static const Color destructiveDeep = Color(0xFFDC2626);
  static const Color admin = Color(0xFF1D9BF0);
  static const Color member = Color(0xFF9C97AC);

  // Token struktural (dibaca dari aksen aktif)
  static Color get background => latarTengah;
  static Color get surface => const Color(0x0DFFFFFF);
  static Color get elevated => const Color(0x1FFFFFFF);
  static Color get border => hairline;

  static Aksen get aksen => ThemeController.instance.value;
  static Color get accent => aksen.primaryColor;
  static Color get action => aksen.actionFromColor;
  static Color get actionTo => aksen.actionToColor;
  static Color get glowTop => aksen.glowTopColor;
  static Color get glowBottom => aksen.glowBottomColor;
  static Color get bannerFrom => aksen.bannerFromColor;
  static Color get bannerTo => aksen.bannerToColor;

  static LinearGradient get primaryBrush => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color.lerp(action, Colors.white, 0.06)!, action],
  );

  static Color get pilihanBrush => action.withValues(alpha: 0.28);
  static Color get tagIsi => action.withValues(alpha: 0.30);
  static Color get tagTeks => Color.lerp(text, accent, 0.35)!;

  static const LinearGradient latarGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.35, 0.65, 1.0],
    colors: [latarAtas, latarAtasTengah, latarTengah, latarBawah],
  );

  static const double space = 24.0;
  static const double radius = 18.0;
  static const Duration motion = Duration(milliseconds: 240);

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
        onPrimary: Colors.white,
        secondary: const Color(0x1FFFFFFF),
        onSecondary: secondaryText,
        surface: sheetSurface,
        onSurface: text,
        error: rose,
        onError: Colors.white,
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          fontSize: 27,
          fontWeight: FontWeight.w800,
          height: 1.18,
          letterSpacing: -.5,
          color: text,
        ),
        headlineMedium: TextStyle(
          fontSize: 23,
          fontWeight: FontWeight.w800,
          height: 1.26,
          letterSpacing: -.4,
          color: text,
        ),
        headlineSmall: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          height: 1.3,
          letterSpacing: -.3,
          color: text,
        ),
        titleLarge: TextStyle(
          fontSize: 18.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -.2,
          color: text,
        ),
        titleMedium: TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.w700,
          color: text,
        ),
        titleSmall: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: text,
        ),
        bodyLarge: TextStyle(fontSize: 15, height: 1.47, color: text),
        bodyMedium: TextStyle(fontSize: 14, height: 1.43, color: secondaryText),
        bodySmall: TextStyle(fontSize: 12.5, height: 1.44, color: muted),
        labelLarge: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: text,
        ),
        labelMedium: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: secondaryText,
        ),
        labelSmall: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: muted,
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
          disabledBackgroundColor: const Color(0x1FFFFFFF),
          disabledForegroundColor: muted,
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(50),
          ),
          textStyle: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: text,
          backgroundColor: const Color(0x1FFFFFFF),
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
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          foregroundColor: text,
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
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: primary, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: const Color(0x1FFFFFFF),
        selectedColor: actionColor.withValues(alpha: 0.28),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
        labelStyle: const TextStyle(fontSize: 12, color: secondaryText),
        padding: const EdgeInsets.all(8),
      ),
      checkboxTheme: CheckboxThemeData(
        side: const BorderSide(color: Color(0x66FFFFFF), width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? actionColor
              : const Color(0x1FFFFFFF),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: sheetSurface,
        contentTextStyle: TextStyle(color: text),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: sheetSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: sheetSurface,
        modalBackgroundColor: sheetSurface,
        showDragHandle: true,
        dragHandleColor: Color(0x38FFFFFF),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: const Color(0x1FFFFFFF),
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

class KyoraDimens {
  const KyoraDimens({
    required this.kelas,
    required this.lebarLayar,
    required this.paddingLayar,
    required this.lebarMaksKonten,
    required this.navBarTinggi,
    required this.navBarPaddingH,
    required this.navBarPaddingV,
    required this.navBarMaksLebar,
    required this.navBarIkon,
    required this.navBarLabelSp,
    required this.navBarBobotAktif,
  });
  final KelasLayar kelas;
  final double lebarLayar;
  final double paddingLayar;
  final double lebarMaksKonten;
  final double navBarTinggi;
  final double navBarPaddingH;
  final double navBarPaddingV;
  final double navBarMaksLebar;
  final double navBarIkon;
  final double navBarLabelSp;
  final double navBarBobotAktif;

  bool get kompak => kelas == KelasLayar.kompak;

  static KyoraDimens hitung(double lebarDp) {
    if (lebarDp < 360) {
      return const KyoraDimens(
        kelas: KelasLayar.kompak,
        lebarLayar: 0,
        paddingLayar: 12,
        lebarMaksKonten: double.infinity,
        navBarTinggi: 60,
        navBarPaddingH: 10,
        navBarPaddingV: 8,
        navBarMaksLebar: double.infinity,
        navBarIkon: 20,
        navBarLabelSp: 11.5,
        navBarBobotAktif: 2.15,
      );
    }
    if (lebarDp < 420) {
      return KyoraDimens(
        kelas: KelasLayar.standar,
        lebarLayar: lebarDp,
        paddingLayar: 16,
        lebarMaksKonten: double.infinity,
        navBarTinggi: 64,
        navBarPaddingH: 14,
        navBarPaddingV: 10,
        navBarMaksLebar: double.infinity,
        navBarIkon: 22,
        navBarLabelSp: 12,
        navBarBobotAktif: 2.3,
      );
    }
    if (lebarDp < 600) {
      return KyoraDimens(
        kelas: KelasLayar.lebar,
        lebarLayar: lebarDp,
        paddingLayar: 18,
        lebarMaksKonten: double.infinity,
        navBarTinggi: 64,
        navBarPaddingH: 16,
        navBarPaddingV: 10,
        navBarMaksLebar: 480,
        navBarIkon: 22,
        navBarLabelSp: 12,
        navBarBobotAktif: 2.3,
      );
    }
    return KyoraDimens(
      kelas: KelasLayar.tablet,
      lebarLayar: lebarDp,
      paddingLayar: 24,
      lebarMaksKonten: 760,
      navBarTinggi: 64,
      navBarPaddingH: 20,
      navBarPaddingV: 10,
      navBarMaksLebar: 520,
      navBarIkon: 22,
      navBarLabelSp: 12.5,
      navBarBobotAktif: 2.3,
    );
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
      oldWidget.dimens.lebarLayar != dimens.lebarLayar;
}

TextScaler skalaFontAman(TextScaler base) =>
    TextScaler.linear(base.scale(1.0).clamp(0.85, 1.15).toDouble());
