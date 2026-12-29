import 'package:flutter/material.dart';

import '../screens/public_profile_screen.dart';
import '../theme.dart';
import 'clan_badge.dart';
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
        const SizedBox(height: 30),
        AvatarPapan(
          url: avatar,
          nama: nama,
          size: 84,
          bingkai: bingkai,
          userId: userId,
        ),
        const SizedBox(height: 34),
        NamaBercentangPapan(
          nama: nama,
          fontSize: 18,
          centang: centang,
          bingkaiCentang: bingkaiCentang,
          frameId: bingkai,
          tengah: true,
        ),
        const SizedBox(height: 6),
        LencanaClanUser(userId, tinggi: 38),
        const SizedBox(height: 14),
        Row(
          spacing: 8,
          children: [
            AngkaIntip('Peringkat $papan', '#$rank', warnaPeringkat(rank)),
            AngkaIntip('Skor', nilai, K.text),
            if (keterangan.isNotEmpty) AngkaIntip('Rincian', keterangan, K.text),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: userId.isEmpty
                ? null
                : () => Navigator.pop(sheet, true),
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

class AngkaIntip extends StatelessWidget {
  const AngkaIntip(this.label, this.nilai, this.warna, {super.key});
  final String label, nilai;
  final Color warna;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: K.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              nilai,
              maxLines: 1,
              style: TextStyle(
                color: warna,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: K.muted, fontSize: 10.5),
          ),
        ],
      ),
    ),
  );
}
