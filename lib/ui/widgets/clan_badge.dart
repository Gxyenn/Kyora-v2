import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart' show AppFailure;
import '../../data/lencana_pengguna.dart';
import '../../data/models.dart' show textOf;
import '../../state/app_state.dart';
import '../screens/clan_screen.dart';
import 'clan_ui.dart';
import 'common.dart';
import 'efek_ketuk.dart';

export '../../data/lencana_pengguna.dart'
    show
        LencanaClan,
        aksesGifAvatar,
        catatLencanaClanManual,
        catatLencanaPengguna,
        indeksStyleClanDariKode,
        indeksStyleClanDariLevel,
        kodeTierClan,
        kodeTierClanDariLevel,
        lencanaClan,
        levelAwalStyleClan,
        namaTierClan,
        peringkatBadgeClanDariLevel,
        romawiPeringkatClan,
        warnaTierClanHex;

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
              tier: lama.tier,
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

/// Plat clan yang bisa diketuk menuju clan-nya. Secara bawaan area
/// sentuhnya persis ukuran visual plat ([sentuhMin] 0 = setinggi plat)
/// supaya baris identitas tidak menggelembung/renggang; pemanggil yang
/// memang punya ruang boleh meminta area sentuh lebih besar. Gestur-nya
/// menang atas ketuk pesan/profil di sekitarnya karena
/// [GestureDetector] terdalam yang menerima arena.
class PlatClanKetuk extends StatelessWidget {
  const PlatClanKetuk({
    super.key,
    required this.tag,
    required this.emblem,
    required this.warna,
    required this.level,
    this.tinggi = 30,
    this.clanId = '',
    this.userId = '',
    this.tier = '',
    this.warnaHex,
    this.sentuhMin = 0,
    this.mentokKiri = false,
  });
  final String tag, emblem, clanId, userId, tier;
  final Color warna;
  final String? warnaHex;
  final int level;
  final double tinggi;

  /// Badan medali mentok sisi kiri baris (lihat [PlatClan.mentokKiri]).
  final bool mentokKiri;

  /// Area sentuh minimal; 0 berarti persis tinggi visual plat.
  final double sentuhMin;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Buka clan $tag',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => EfekKetuk.lalu(
        context,
        () => bukaClanDariBadge(context, clanId: clanId, userId: userId),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: sentuhMin > 0 ? sentuhMin : tinggi,
          minHeight: sentuhMin > 0 ? sentuhMin : tinggi,
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: EfekKetuk(
            warna: warna,
            child: PlatClan(
              tag: tag,
              emblem: emblem,
              warna: warna,
              warnaHex: warnaHex,
              tier: tier,
              level: level,
              tinggi: tinggi,
              mentokKiri: mentokKiri,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Plat clan (emblem + tag) milik [userId], dipasang di samping badge
/// level. Diketuk membuka clan pemiliknya. Kosong selama datanya belum ada.
///
/// Persis chip Kotlin (`LencanaClanChip`): tinggi bawaan 30 dan ornamen
/// memakai awal tier-nya (level persis clan tidak ikut payload per-user),
/// warna/emblem gacha menang atas warna/emblem tier.
class LencanaClanUser extends StatelessWidget {
  const LencanaClanUser(
    this.userId, {
    super.key,
    this.tinggi = 30,
    this.sentuhMin = 0,
    this.mentokKiri = false,
  });
  final String userId;
  final double tinggi;
  final double sentuhMin;
  final bool mentokKiri;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: lencanaClan,
    builder: (_, peta, _) {
      final l = peta[userId];
      if (l == null) return const SizedBox.shrink();
      final indeks = indeksStyleClanDariKode(l.tier);
      return PlatClanKetuk(
        tag: l.tag,
        emblem: l.emblem,
        warna: warnaTierClan(indeks),
        warnaHex: l.warna,
        tier: l.tier,
        level: levelAwalStyleClan(indeks),
        tinggi: tinggi,
        clanId: l.clanId,
        userId: userId,
        sentuhMin: sentuhMin,
        mentokKiri: mentokKiri,
      );
    },
  );
}
