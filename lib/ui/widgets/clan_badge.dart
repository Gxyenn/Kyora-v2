import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart' show AppFailure;
import '../../data/lencana_pengguna.dart';
import '../../data/models.dart' show textOf;
import '../../state/app_state.dart';
import '../screens/clan_screen.dart';
import 'clan_ui.dart';
import 'common.dart';

export '../../data/lencana_pengguna.dart'
    show LencanaClan, aksesGifAvatar, catatLencanaPengguna, lencanaClan;

/// Buka clan dari badge/plat yang diketuk.
///
/// Clan sendiri maupun clan orang sama-sama masuk [ClanDetailScreen]:
/// layar itu menampilkan beranda + menu + Kelola untuk anggota, dan detail
/// publik (gabung/minta gabung) untuk bukan anggota. Bila [clanId] belum
/// diketahui (payload hanya membawa `clan_tag`), id diresolusi dulu dari
/// profil publik pemilik badge. Tamu/belum masuk diarahkan masuk dulu —
/// aplikasi tidak punya mode tamu, clan butuh sesi.
Future<void> bukaClanDariBadge(
  BuildContext context, {
  String clanId = '',
  String userId = '',
}) async {
  final app = context.read<AppState>();
  if (app.user == null) {
    message(context, const AppFailure('Masuk untuk melihat clan.'));
    return;
  }
  var id = clanId.trim();
  if (id.isEmpty && userId.isNotEmpty) {
    try {
      final profil = await app.cloud.publicProfile(userId);
      id = textOf(profil.data['clan_id']).trim();
      if (id.isNotEmpty) {
        // Simpan supaya ketukan berikutnya langsung membuka.
        final lama = lencanaClan.value[userId];
        if (lama != null && lama.clanId.isEmpty) {
          lencanaClan.value = {
            ...lencanaClan.value,
            userId: (
              tag: lama.tag,
              warna: lama.warna,
              emblem: lama.emblem,
              clanId: id,
            ),
          };
        }
      }
    } catch (_) {
      // Ditangani pesan di bawah.
    }
  }
  if (!context.mounted) return;
  if (id.isEmpty) {
    message(context, const AppFailure('Clan belum bisa dibuka. Coba lagi.'));
    return;
  }
  await openPage(context, ClanDetailScreen(clanId: id));
}

/// Plat clan yang bisa diketuk menuju clan-nya. Area sentuh minimal
/// 40×40 (padding transparan) tanpa mengubah ukuran visual plat, dan
/// gestur-nya menang atas ketuk pesan/profil di sekitarnya karena
/// [GestureDetector] terdalam yang menerima arena.
class PlatClanKetuk extends StatelessWidget {
  const PlatClanKetuk({
    super.key,
    required this.tag,
    required this.emblem,
    required this.warna,
    required this.level,
    this.tinggi = 28,
    this.clanId = '',
    this.userId = '',
  });
  final String tag, emblem, clanId, userId;
  final Color warna;
  final int level;
  final double tinggi;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Buka clan $tag',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => bukaClanDariBadge(context, clanId: clanId, userId: userId),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: PlatClan(
            tag: tag,
            emblem: emblem,
            warna: warna,
            level: level,
            tinggi: tinggi,
          ),
        ),
      ),
    ),
  );
}

/// Plat clan (emblem + tag) milik [userId], dipasang di samping badge
/// level. Diketuk membuka clan pemiliknya. Kosong selama datanya belum ada.
class LencanaClanUser extends StatelessWidget {
  const LencanaClanUser(this.userId, {super.key, this.tinggi = 28});
  final String userId;
  final double tinggi;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: lencanaClan,
    builder: (_, peta, _) {
      final l = peta[userId];
      if (l == null) return const SizedBox.shrink();
      return PlatClanKetuk(
        tag: l.tag,
        emblem: l.emblem,
        warna: warnaHexClan(l.warna, const Color(0xFF64748B)),
        level: 1,
        tinggi: tinggi,
        clanId: l.clanId,
        userId: userId,
      );
    },
  );
}
