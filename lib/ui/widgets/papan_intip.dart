import 'package:flutter/material.dart';

import '../screens/public_profile_screen.dart';
import '../theme.dart';
import 'clan_badge.dart';
import 'clan_ui.dart' show Foto, FotoLabel;
import 'common.dart';
import 'podium_papan.dart';
import 'tag_user.dart';

/// Lembar intip pengguna dari papan peringkat: ringkasan dulu, profil penuh
/// hanya bila diminta.
Future<void> intipPeringkat(
  BuildContext context, {
  required String userId,
  required String nama,
  required String avatar,
  required int rank,
  required String papan,
  required String nilai,
  String keterangan = '',
  String bingkai = '',
  Color? centang,
  BingkaiTagUser? bingkaiCentang,
}) async {
  final buka = await showKyoraSheet<bool>(
    context,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 8),
        AvatarPapan(
          url: avatar,
          nama: nama,
          size: 84,
          bingkai: bingkai,
          userId: userId,
        ),
        const SizedBox(height: 14),
        NamaBercentangPapan(
          nama: nama,
          fontSize: 20,
          centang: centang,
          bingkaiCentang: bingkaiCentang,
          frameId: bingkai,
          tengah: true,
        ),
        const SizedBox(height: 6),
        LencanaClanUser(userId, tinggi: 26),
        const SizedBox(height: 14),
        Row(
          spacing: 8,
          children: [
            _Angka('Peringkat $papan', '#$rank', warnaPeringkat(rank)),
            _Angka('Skor', nilai, K.text),
            if (keterangan.isNotEmpty) _Angka('Rincian', keterangan, K.text),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: userId.isEmpty ? null : () => Navigator.pop(sheet, true),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            child: const Text('Lihat profil'),
          ),
        ),
      ],
    ),
  );
  if (buka == true && context.mounted) {
    openPage(context, PublicProfileScreen(userId: userId));
  }
}

class _Angka extends StatelessWidget {
  const _Angka(this.label, this.nilai, this.warna);
  final String label, nilai;
  final Color warna;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      decoration: Foto.dekorKartu(radius: Foto.radiusDalam),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              nilai,
              maxLines: 1,
              style: TextStyle(
                color: warna,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, child: FotoLabel(label)),
        ],
      ),
    ),
  );
}
