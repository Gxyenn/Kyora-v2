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
  cari,
}

/// Ikon Beranda dan Profil terisi Tabler, segaya navbar.
class GambarIkonKyora extends StatelessWidget {
  const GambarIkonKyora(
    this.jenis, {
    super.key,
    this.size = 24,
    this.warna = Colors.white,
    this.isi,
    this.aktif = true,
  });

  final IkonKyora jenis;
  final double size;
  final Color warna;

  /// Tidak dipakai lagi: warna isian mengikuti [warna].
  final Color? isi;

  /// `false` = gaya garis, `true` = terisi.
  final bool aktif;

  @override
  Widget build(BuildContext context) => IkonTabler(switch (jenis) {
    IkonKyora.obrolan => Tabler.obrolan,
    IkonKyora.lonceng => Tabler.lonceng,
    IkonKyora.tukar => Tabler.tukar,
    IkonKyora.teman => Tabler.orang,
    IkonKyora.family => Tabler.rumah,
    IkonKyora.pasangan => Tabler.hati,
    IkonKyora.pesan => Tabler.surat,
    IkonKyora.kyroom => Tabler.headphone,
    IkonKyora.koleksi => Tabler.buku,
    IkonKyora.unduhan => Tabler.unduh,
    IkonKyora.keluar => Tabler.keluar,
    IkonKyora.transaksi => Tabler.struk,
    IkonKyora.masukan => Tabler.lapor,
    IkonKyora.profil => Tabler.orang,
    IkonKyora.pensil => Tabler.pensil,
    IkonKyora.gerigi => Tabler.gerigi,
    IkonKyora.cari => Tabler.cari,
  }, size: size, warna: warna, aktif: aktif);
}
