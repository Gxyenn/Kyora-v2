import 'package:flutter/material.dart';

import '../theme.dart';

/// Satu sumber gaya untuk seluruh halaman Clan.
///
/// Soft ambient glow: permukaan gradasi halus, bayangan lembut, tanpa garis
/// tepi. Garis berkilau hanya untuk pilihan aktif dan kartu utama.
abstract final class GayaClan {
  static const double radiusKartu = 24;
  static const double radiusKontrol = 16;
  static Color get kilau => K.accent;

  static BoxDecoration kartu() => BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.alphaBlend(kilau.withValues(alpha: .13), K.latarTengah),
        Color.alphaBlend(kilau.withValues(alpha: .04), K.latarTengah),
      ],
    ),
    borderRadius: BorderRadius.circular(radiusKartu),
    boxShadow: [
      BoxShadow(
        color: kilau.withValues(alpha: .10),
        blurRadius: 20,
        spreadRadius: -6,
        offset: const Offset(0, 8),
      ),
    ],
  );

  static BoxDecoration kartuUtama({double radius = radiusKartu}) =>
      BoxDecoration(
        color: Color.alphaBlend(kilau.withValues(alpha: .10), K.latarTengah),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: kilau.withValues(alpha: .55)),
        boxShadow: [
          BoxShadow(
            color: kilau.withValues(alpha: .25),
            blurRadius: 22,
            spreadRadius: -4,
          ),
        ],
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
  const ScaffoldClan({super.key, this.appBar, this.body, this.backgroundColor});
  final PreferredSizeWidget? appBar;
  final Widget? body;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) => Theme(
    data: GayaClan.tema(context),
    child: Scaffold(
      appBar: appBar,
      body: body,
      backgroundColor: backgroundColor,
    ),
  );
}
