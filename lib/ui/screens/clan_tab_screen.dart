import 'package:flutter/material.dart';

import '../../data/clan.dart';
import '../widgets/clan_gaya.dart';
import 'clan_beranda.dart';
import 'clan_kelola.dart';
import 'clan_subscreens.dart';

/// Ikon menu clan pada daftar titik tiga; warnanya tetap putih.
const ikonTabClan = <String, IconData>{
  'badge': Icons.shield_rounded,
  'aktivitas': Icons.timeline_rounded,
  'profil': Icons.edit_rounded,
  'join': Icons.login_rounded,
  'persetujuan': Icons.how_to_reg_rounded,
  'role': Icons.workspace_premium_rounded,
  'slot': Icons.group_add_rounded,
  'tinjauan': Icons.fact_check_rounded,
  'undang': Icons.person_add_rounded,
  'blacklist': Icons.block_rounded,
  'lainnya': Icons.more_horiz_rounded,
};

/// Satu menu clan sebagai halaman penuh.
class ClanTabScreen extends StatelessWidget {
  const ClanTabScreen({
    super.key,
    required this.clanId,
    required this.me,
    required this.tab,
    required this.judul,
    this.onChanged,
    this.onLeftOrDisbanded,
  });
  final String clanId, tab, judul;
  final ClanMe me;
  final VoidCallback? onChanged, onLeftOrDisbanded;

  @override
  Widget build(BuildContext context) => ScaffoldClan(
    backgroundColor: Colors.transparent,
    appBar: AppBar(title: Text(judul)),
    body: tab == 'aktivitas'
        ? PanelAktivitasClan(clanId: clanId)
        : SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 120),
            child: SizedBox(
              width: double.infinity,
              child: ClanKelola(
                clanId: clanId,
                me: me,
                tab: tab,
                onChanged: onChanged,
                onLeftOrDisbanded: onLeftOrDisbanded,
                onOpenGacha: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ClanGachaScreen(
                      clanId: clanId,
                      canManage: me.role == 'leader' || me.role == 'vice',
                    ),
                  ),
                ),
              ),
            ),
          ),
  );
}
