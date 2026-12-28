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

  static BoxDecoration kartu() => BoxDecoration(
    color: K.kartuTipis,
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
          backgroundColor: K.kartuTipis,
          side: BorderSide.none,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: pil, textStyle: huruf),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: K.kartuTipis,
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
        backgroundColor: K.kartuTipis,
        selectedColor: kilau.withValues(alpha: .35),
        side: BorderSide.none,
        shape: pil,
      ),
      tabBarTheme: dasar.tabBarTheme.copyWith(
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: kilau.withValues(alpha: .28),
          borderRadius: BorderRadius.circular(50),
        ),
        labelColor: K.text,
        unselectedLabelColor: K.muted,
      ),
      dialogTheme: dasar.dialogTheme.copyWith(
        backgroundColor: Color.alphaBlend(
          kilau.withValues(alpha: .08),
          K.latarTengah,
        ),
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
  Widget build(BuildContext context) => Theme(
    data: GayaClan.tema(context),
    child: Scaffold(
      appBar: appBar,
      body: body,
      bottomNavigationBar: bawah,
      extendBodyBehindAppBar: dibelakangBar,
      backgroundColor: backgroundColor,
    ),
  );
}
