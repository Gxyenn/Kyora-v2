import 'package:flutter/material.dart';

import 'ikon_tabler.dart';

/// Jenis ikon untuk Beranda dan Profil.
enum IkonKyora {
  obrolan,
  lonceng,
  tukar,
  teman,
  family,
  pasangan,
  pesan,
  kyroom,
  koleksi,
  unduhan,
  keluar,
  transaksi,
  masukan,
  profil,
  pensil,
  gerigi,
}

/// Ikon Beranda dan Profil bergaya garis Tabler.
class GambarIkonKyora extends StatelessWidget {
  const GambarIkonKyora(
    this.jenis, {
    super.key,
    this.size = 24,
    this.warna = Colors.white,
    this.isi,
  });

  final IkonKyora jenis;
  final double size;
  final Color warna;

  /// Tidak dipakai lagi: ikon garis tanpa isian.
  final Color? isi;

  @override
  Widget build(BuildContext context) => IkonTabler(switch (jenis) {
    IkonKyora.obrolan => Tabler.messageCircle,
    IkonKyora.lonceng => Tabler.bell,
    IkonKyora.tukar => Tabler.arrowsExchange,
    IkonKyora.teman => Tabler.users,
    IkonKyora.family => Tabler.homeHeart,
    IkonKyora.pasangan => Tabler.hearts,
    IkonKyora.pesan => Tabler.mailHeart,
    IkonKyora.kyroom => Tabler.headphones,
    IkonKyora.koleksi => Tabler.book,
    IkonKyora.unduhan => Tabler.download,
    IkonKyora.keluar => Tabler.logout,
    IkonKyora.transaksi => Tabler.receipt,
    IkonKyora.masukan => Tabler.inbox,
    IkonKyora.profil => Tabler.idBadge,
    IkonKyora.pensil => Tabler.pencil,
    IkonKyora.gerigi => Tabler.settings,
  }, size: size, warna: warna);
}
