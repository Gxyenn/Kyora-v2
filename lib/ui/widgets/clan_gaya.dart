import 'package:flutter/material.dart';

import '../theme.dart';

/// Satu sumber gaya untuk seluruh halaman Clan: kartu datar, sudut dan jarak
/// seragam, tanpa garis tepi maupun efek pendar.
abstract final class GayaClan {
  static const double radiusKartu = 20;
  static const double radiusKontrol = 14;

  /// Jarak antar bagian dalam satu halaman.
  static const double jarak = 12;
  static Color get kilau => K.accent;

  /// Latar halaman: hitam seperti splash. Semua isian di atasnya solid.
  static const Color latar = K.latarTengah;
  static const Color isiKartu = Color(0xFF121216);
  static const Color isiKontrol = Color(0xFF1F1F25);

  /// Warna sorot yang sudah dicampur ke [dasar], jadi tidak tembus pandang.
  static Color tint(Color warna, double alpha, [Color dasar = isiKartu]) =>
      Color.alphaBlend(warna.withValues(alpha: alpha), dasar);

  static BoxDecoration kartu() => BoxDecoration(
    color: isiKartu,
    borderRadius: BorderRadius.circular(radiusKartu),
  );

  static BoxDecoration kartuUtama({double radius = radiusKartu}) =>
      BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(radius),
      );

  /// Tema kontrol (tombol, kolom isian, chip, tab, dialog) halaman Clan.
  static ThemeData tema(BuildContext context) {
    final dasar = Theme.of(context);
    const pil = StadiumBorder();
    const ukuran = Size(64, 48);
    const huruf = TextStyle(fontWeight: FontWeight.w700, fontSize: 14);
    final kolom = OutlineInputBorder(
      borderRadius: BorderRadius.circular(radiusKontrol),
      borderSide: BorderSide.none,
    );
    return dasar.copyWith(
      appBarTheme: dasar.appBarTheme.copyWith(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: (dasar.textTheme.titleLarge ?? const TextStyle())
            .copyWith(
              color: K.text,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -.4,
            ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: ukuran,
          shape: pil,
          textStyle: huruf,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: ukuran,
          shape: pil,
          textStyle: huruf,
          foregroundColor: K.text,
          backgroundColor: isiKontrol,
          side: BorderSide.none,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: pil, textStyle: huruf),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isiKontrol,
        border: kolom,
        enabledBorder: kolom,
        focusedBorder: kolom.copyWith(
          borderSide: BorderSide(color: kilau.withValues(alpha: .7)),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      chipTheme: dasar.chipTheme.copyWith(
        backgroundColor: isiKontrol,
        selectedColor: tint(kilau, .35),
        side: BorderSide.none,
        shape: pil,
      ),
      tabBarTheme: dasar.tabBarTheme.copyWith(
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: tint(kilau, .28),
          borderRadius: BorderRadius.circular(50),
        ),
        labelColor: K.text,
        unselectedLabelColor: K.muted,
      ),
      dialogTheme: dasar.dialogTheme.copyWith(
        backgroundColor: K.sheetSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusKartu),
        ),
      ),
    );
  }
}

/// Kerangka halaman Clan: [Scaffold] dengan tema Clan.
class ScaffoldClan extends StatelessWidget {
  const ScaffoldClan({
    super.key,
    this.appBar,
    this.body,
    this.backgroundColor,
    this.bawah,
    this.dibelakangBar = false,
  });
  final Widget? bawah;
  final bool dibelakangBar;
  final PreferredSizeWidget? appBar;
  final Widget? body;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final asli = backgroundColor == null || backgroundColor!.a == 0;
    final halaman = Scaffold(
      appBar: appBar,
      body: body,
      bottomNavigationBar: bawah,
      extendBodyBehindAppBar: dibelakangBar,
      backgroundColor: asli ? Colors.transparent : backgroundColor,
    );
    return Theme(
      data: GayaClan.tema(context),
      // Latar asli aplikasi (gradasi + salju). Gradasinya solid, jadi
      // halaman di belakang tidak tembus.
      child: asli
          ? KyoraBackdrop(menutupLayar: true, child: halaman)
          : halaman,
    );
  }
}
