import 'package:flutter/material.dart';

import '../widgets/clan_ui.dart';
import '../widgets/papan_clan.dart';

/// Papan peringkat Clan — paritas dengan `ClanPeringkat.kt` di Kotlin.
/// Isi papan (podium, daftar, bar Clan kamu) ada di [PapanClan] dan dipakai
/// juga oleh tab Clan di Leaderboard.
class ClanPeringkatScreen extends StatelessWidget {
  const ClanPeringkatScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: AppBar(title: const Text('Peringkat Clan')),
    body: const LatarClan(child: SafeArea(child: PapanClan())),
  );
}
