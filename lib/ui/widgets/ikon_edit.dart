import 'package:flutter/material.dart';

import '../theme.dart';
import 'ikon_tabler.dart';

/// Jenis ikon untuk Edit Profil, chat, dan kartu gift.
enum EditIkon {
  profil,
  border,
  warna,
  badge,
  nama,
  username,
  bio,
  ikonProfil,
  foto,
  atur,
  blur,
  hapus,
  kunci,
  pensil,
  salin,
  stiker,
  polling,
  hadiah,
  simpan,
}

/// Ikon segaya navbar: garis saat diam, terisi saat aktif.
class KyoraEditIcon extends StatelessWidget {
  const KyoraEditIcon(
    this.jenis, {
    super.key,
    this.size = 24,
    this.aktif = true,
    this.warna,
  });

  final EditIkon jenis;
  final double size;
  final bool aktif;
  final Color? warna;

  @override
  Widget build(BuildContext context) => IkonTabler(
    switch (jenis) {
      EditIkon.profil => Tabler.orang,
      EditIkon.border => Tabler.segienam,
      EditIkon.warna => Tabler.tetes,
      EditIkon.badge => Tabler.lencana,
      EditIkon.nama => Tabler.label,
      EditIkon.username => Tabler.at,
      EditIkon.bio => Tabler.teks,
      EditIkon.ikonProfil => Tabler.wajah,
      EditIkon.foto => Tabler.foto,
      EditIkon.atur => Tabler.atur,
      EditIkon.blur => Tabler.blur,
      EditIkon.hapus => Tabler.sampah,
      EditIkon.kunci => Tabler.kunci,
      EditIkon.pensil => Tabler.pensil,
      EditIkon.salin => Tabler.salin,
      EditIkon.stiker => Tabler.senyum,
      EditIkon.polling => Tabler.polling,
      EditIkon.hadiah => Tabler.kado,
      EditIkon.simpan => Tabler.penanda,
    },
    size: size,
    aktif: aktif,
    warna: warna ?? (aktif ? Colors.white : K.muted),
  );
}
