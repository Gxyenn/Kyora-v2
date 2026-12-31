import 'package:flutter/material.dart';

import '../core/config.dart';
import '../data/models.dart';
import '../data/push_payload.dart';
import '../state/app_state.dart';
import 'screens/afinitas_screen.dart';
import 'screens/catur_screen.dart';
import 'screens/chat_manager_screen.dart';
import 'screens/detail_screen.dart';
import 'screens/clan_screen.dart';
import 'screens/episode_open.dart';
import 'screens/global_chat_screen.dart';
import 'screens/panel_trx_screen.dart';
import 'screens/premium_screen.dart';
import 'screens/system_screen.dart';
import 'widgets/common.dart';

/// Buka layar tujuan tap notifikasi (cermin routing MainActivity Kotlin,
/// dengan perbaikan premium_trx & clan_leader_transfer).
Future<void> bukaTujuanPush(
  BuildContext context,
  PushPayload p,
  AppState app,
) async {
  final owner =
      (app.user?.isOwner ?? false) || AppConfig.isOwner(app.user?.email ?? '');
  final pesan = pesanTujuan(p);
  switch (tujuanUntuk(p, isOwner: owner)) {
    case PushTujuan.detailJudul:
      // Slug bertanda mode menentukan katalog detailnya (anime polos,
      // donghua dh--, komik mg--/mw--/mh--).
      await openPage(context, DetailScreen(slug: p.slugDetail));
    case PushTujuan.episodeKomentar:
      await openEpisodeSlug(context, p.episode, komentarId: p.komentar);
    case PushTujuan.chatPribadi:
      await openPage(
        context,
        GlobalChatScreen(
          peer: ChatPerson(
            id: p.dari,
            name: p.nama.isEmpty ? 'Pengguna' : p.nama,
            avatar: p.avatar,
            role: p.peran.isEmpty ? 'member' : p.peran,
            avatarFrame: p.bingkai,
          ),
          pesanAwal: pesan.isEmpty ? null : pesan,
        ),
        ringan: true,
      );
    case PushTujuan.globalRoom:
      await openPage(
        context,
        GlobalChatScreen(
          roomId: p.room.isEmpty ? null : p.room,
          pesanAwal: pesan.isEmpty ? null : pesan,
        ),
        ringan: true,
      );
    case PushTujuan.clan:
      await openPage(context, const ClanScreen());
    case PushTujuan.afinitas:
      await openPage(context, const AfinitasScreen());
    case PushTujuan.chatManager:
      await openPage(context, const ChatManagerScreen());
    case PushTujuan.system:
      await openPage(context, const SystemScreen());
    case PushTujuan.game:
      await openPage(context, const GameCaturScreen());
    case PushTujuan.panelTransaksi:
      await openPage(context, const PanelTrxScreen());
    case PushTujuan.premium:
      await openPage(context, const PremiumScreen());
    case PushTujuan.tidakAda:
      break;
  }
}
